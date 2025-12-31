defmodule FlashSales.Services.OrderService do
  @moduledoc """
  Servicio de negocio para la gestión de órdenes de compra.

  Este módulo implementa el flujo crítico de creación de órdenes en un sistema
  de ventas flash con alta concurrencia. Utiliza Redis para operaciones atómicas
  de stock y una cola de mensajes para procesamiento asíncrono.

  ## Flujo de creación de orden

  1. Valida que la cantidad sea mayor a 0
  2. Decrementa stock atómicamente en Redis (previene overselling)
  3. Si hay cache miss, carga producto desde DB y actualiza caché
  4. Crea la orden en PostgreSQL con estado PENDING
  5. Encola el job en Redis para procesamiento asíncrono
  6. Si cualquier paso falla después del decremento, hace rollback del stock

  ## Garantías de consistencia

  - **Atomicidad en Redis**: El decremento de stock usa Lua scripts
  - **Rollback automático**: Si falla la creación de orden o encolado,
    se restaura el stock en caché
  - **Procesamiento eventual**: Los workers confirman la orden en DB

  ## Ejemplo de uso

      attrs = %{
        product_id: "550e8400-e29b-41d4-a716-446655440000",
        user_id: "660e8400-e29b-41d4-a716-446655440001",
        quantity: 2
      }
      {:ok, order} = OrderService.create(attrs)
  """

  alias FlashSales.Domain.{Order, QueueOrder}
  alias FlashSales.Adapters.Postgres.{ProductRepository, OrderRepository}
  alias FlashSales.Adapters.Redis.{CacheRepository, QueueRepository}

  require Logger

  @doc """
  Crea una nueva orden de compra.

  Esta función implementa el flujo completo de creación de orden con
  manejo de stock atómico y encolado para procesamiento asíncrono.

  ## Parámetros

  - `attrs` - Mapa con los atributos de la orden:
    - `:product_id` (requerido) - UUID del producto a comprar
    - `:user_id` (requerido) - UUID del usuario que realiza la compra
    - `:quantity` (requerido) - Cantidad a comprar (debe ser > 0)

  ## Retorno

  - `{:ok, order}` - Orden creada exitosamente (estado PENDING)
  - `{:error, :invalid_quantity}` - Cantidad <= 0
  - `{:error, :invalid_product_id}` - product_id vacío o inválido
  - `{:error, :invalid_user_id}` - user_id vacío o inválido
  - `{:error, :insufficient_stock}` - Stock insuficiente para la cantidad
  - `{:error, :product_not_found}` - El producto no existe
  - `{:error, reason}` - Error de base de datos, caché o cola

  ## Ejemplo

      iex> attrs = %{product_id: "prod-uuid", user_id: "user-uuid", quantity: 2}
      iex> OrderService.create(attrs)
      {:ok, %Order{id: "...", status: :pending, quantity: 2}}

      iex> OrderService.create(%{product_id: "prod-uuid", user_id: "user-uuid", quantity: 0})
      {:error, :invalid_quantity}

  ## Notas de implementación

  El stock se decrementa en Redis ANTES de crear la orden en DB.
  Esto previene overselling pero requiere rollback si fallan pasos posteriores.
  """
  @spec create(map()) :: {:ok, Order.t()} | {:error, term()}
  def create(attrs) when is_map(attrs) do
    with :ok <- validate_quantity(attrs),
         :ok <- validate_product_id(attrs),
         :ok <- validate_user_id(attrs) do
      product_id = Map.get(attrs, :product_id)
      user_id = Map.get(attrs, :user_id)
      quantity = Map.get(attrs, :quantity)

      # Paso 1: Decrementar stock atómicamente en caché
      case decrement_stock_in_cache(product_id, quantity) do
        :ok ->
          # Paso 2: Crear orden y encolar job
          create_order_and_enqueue(product_id, user_id, quantity)

        {:error, :not_found} ->
          # Cache miss - cargar desde DB y reintentar
          handle_cache_miss(product_id, user_id, quantity)

        {:error, :product_not_found_in_cache} ->
          # Cache miss - cargar desde DB y reintentar
          handle_cache_miss(product_id, user_id, quantity)

        {:error, reason} = error ->
          Logger.error("Error al decrementar stock en caché: #{inspect(reason)}")
          error
      end
    end
  end

  # ============================================================================
  # Funciones privadas de validación
  # ============================================================================

  @spec validate_quantity(map()) :: :ok | {:error, :invalid_quantity}
  defp validate_quantity(%{quantity: quantity}) when is_integer(quantity) and quantity > 0 do
    :ok
  end

  defp validate_quantity(_), do: {:error, :invalid_quantity}

  @spec validate_product_id(map()) :: :ok | {:error, :invalid_product_id}
  defp validate_product_id(%{product_id: product_id})
       when is_binary(product_id) and byte_size(product_id) > 0 do
    :ok
  end

  defp validate_product_id(_), do: {:error, :invalid_product_id}

  @spec validate_user_id(map()) :: :ok | {:error, :invalid_user_id}
  defp validate_user_id(%{user_id: user_id})
       when is_binary(user_id) and byte_size(user_id) > 0 do
    :ok
  end

  defp validate_user_id(_), do: {:error, :invalid_user_id}

  # ============================================================================
  # Funciones privadas de stock
  # ============================================================================

  @spec decrement_stock_in_cache(String.t(), pos_integer()) :: :ok | {:error, term()}
  defp decrement_stock_in_cache(product_id, quantity) do
    CacheRepository.rest_stock_product(product_id, quantity)
  end

  @spec rollback_stock_in_cache(String.t(), pos_integer()) :: :ok | {:error, term()}
  defp rollback_stock_in_cache(product_id, quantity) do
    case CacheRepository.sum_stock_product(product_id, quantity) do
      :ok ->
        Logger.info("Rollback de stock exitoso para producto #{product_id}: +#{quantity}")
        :ok

      {:error, reason} ->
        Logger.error(
          "Error en rollback de stock para producto #{product_id}: #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  # ============================================================================
  # Funciones privadas de cache miss
  # ============================================================================

  @spec handle_cache_miss(String.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp handle_cache_miss(product_id, user_id, quantity) do
    Logger.debug("Cache miss para producto #{product_id}, cargando desde DB")

    # Cargar producto desde DB
    case ProductRepository.get_by_id(product_id) do
      {:ok, product} ->
        # Guardar en caché
        case CacheRepository.set_product(product) do
          :ok ->
            Logger.debug("Producto #{product_id} cargado en caché desde DB")
            # Reintentar decremento de stock
            retry_with_cached_product(product_id, user_id, quantity)

          {:error, cache_error} ->
            Logger.error("Error al guardar producto en caché: #{inspect(cache_error)}")
            {:error, cache_error}
        end

      {:error, :not_found} ->
        {:error, :product_not_found}

      {:error, reason} = error ->
        Logger.error("Error al obtener producto de DB: #{inspect(reason)}")
        error
    end
  end

  @spec retry_with_cached_product(String.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp retry_with_cached_product(product_id, user_id, quantity) do
    case decrement_stock_in_cache(product_id, quantity) do
      :ok ->
        create_order_and_enqueue(product_id, user_id, quantity)

      {:error, reason} = error ->
        Logger.error("Error al decrementar stock después de cache refresh: #{inspect(reason)}")
        error
    end
  end

  # ============================================================================
  # Funciones privadas de creación de orden
  # ============================================================================

  @spec create_order_and_enqueue(String.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp create_order_and_enqueue(product_id, user_id, quantity) do
    now = DateTime.utc_now()

    order = %Order{
      id: UUID.uuid4(),
      product_id: product_id,
      user_id: user_id,
      quantity: quantity,
      status: :pending,
      created_at: now,
      updated_at: now
    }

    # Paso 2: Crear orden en DB con estado PENDING
    case OrderRepository.create(order) do
      :ok ->
        # Paso 3: Encolar job para procesamiento asíncrono
        enqueue_order_job(order, product_id, quantity)

      {:error, reason} = error ->
        # Rollback del stock en caché
        Logger.error("Error al crear orden en DB: #{inspect(reason)}, haciendo rollback")
        rollback_stock_in_cache(product_id, quantity)
        error
    end
  end

  @spec enqueue_order_job(Order.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp enqueue_order_job(order, product_id, quantity) do
    queue_order = QueueOrder.from_order(order)

    case QueueRepository.send(queue_order) do
      :ok ->
        Logger.info("Orden #{order.id} creada y encolada exitosamente")
        {:ok, order}

      {:error, reason} = error ->
        # Rollback del stock en caché
        # Nota: La orden ya está en DB con estado PENDING
        # El worker de recuperación puede manejar esto
        Logger.error("Error al encolar orden #{order.id}: #{inspect(reason)}, haciendo rollback")
        rollback_stock_in_cache(product_id, quantity)

        # Marcar orden como FAILED ya que no se pudo encolar
        case OrderRepository.set_status(order.id, "FAILED") do
          :ok ->
            Logger.info("Orden #{order.id} marcada como FAILED")

          {:error, status_error} ->
            Logger.error("Error al marcar orden como FAILED: #{inspect(status_error)}")
        end

        error
    end
  end
end

defmodule FlashSales.Services.ProductService do
  @moduledoc """
  Servicio de negocio para la gestión de productos.

  Este módulo orquesta las operaciones de productos utilizando una estrategia
  cache-first: primero intenta obtener datos del caché Redis, y si falla,
  consulta la base de datos PostgreSQL y actualiza el caché.

  ## Responsabilidades

  - Validar datos de entrada para productos
  - Generar UUIDs para nuevos productos
  - Coordinar operaciones entre caché y base de datos
  - Mantener sincronizado el caché con la fuente de verdad (PostgreSQL)

  ## Arquitectura

  Sigue el patrón de arquitectura hexagonal, donde este servicio actúa como
  el núcleo de negocio que utiliza puertos (behaviours) para comunicarse
  con los adaptadores de infraestructura.

  ## Ejemplo de uso

      # Guardar un nuevo producto
      attrs = %{name: "iPhone 15", stock: 100, price: 999.99}
      {:ok, product} = ProductService.save(attrs)

      # Obtener un producto por ID (cache-first)
      {:ok, product} = ProductService.get_by_id("550e8400-e29b-41d4-a716-446655440000")
  """

  alias FlashSales.Domain.Product
  alias FlashSales.Adapters.Postgres.ProductRepository
  alias FlashSales.Adapters.Redis.CacheRepository

  require Logger

  @doc """
  Guarda un nuevo producto en el sistema.

  Esta función realiza las siguientes operaciones:
  1. Valida los datos de entrada
  2. Genera un UUID v4 para el producto
  3. Crea la estructura del producto con timestamps
  4. Guarda el producto en PostgreSQL (fuente de verdad)
  5. Almacena el producto en caché Redis

  ## Parámetros

  - `attrs` - Mapa con los atributos del producto:
    - `:name` (requerido) - Nombre del producto
    - `:stock` (requerido) - Cantidad inicial en inventario (>= 0)
    - `:price` (requerido) - Precio del producto (> 0)
    - `:status` (opcional) - Estado inicial, por defecto `:available`

  ## Retorno

  - `{:ok, product}` - Producto creado exitosamente
  - `{:error, :invalid_name}` - Nombre vacío o inválido
  - `{:error, :invalid_stock}` - Stock negativo
  - `{:error, :invalid_price}` - Precio no positivo
  - `{:error, reason}` - Error de base de datos o caché

  ## Ejemplo

      iex> attrs = %{name: "MacBook Pro", stock: 50, price: 2499.99}
      iex> ProductService.save(attrs)
      {:ok, %Product{id: "...", name: "MacBook Pro", stock: 50, price: 2499.99, status: :available}}

      iex> ProductService.save(%{name: "", stock: 10, price: 100.0})
      {:error, :invalid_name}
  """
  @spec save(map()) :: {:ok, Product.t()} | {:error, term()}
  def save(attrs) when is_map(attrs) do
    #validacion del cuerpo
    with :ok <- validate_name(attrs),
         :ok <- validate_stock(attrs),
         :ok <- validate_price(attrs) do
      now = DateTime.utc_now()

      product = %Product{
        id: UUID.uuid4(),
        name: Map.get(attrs, :name),
        stock: Map.get(attrs, :stock, 0),
        price: Map.get(attrs, :price, 0.0),
        status: Map.get(attrs, :status, :available),
        created_at: now,
        updated_at: now
      }

      # Guardar en base de datos (fuente de verdad)
      case ProductRepository.save(product) do
        :ok ->
          # Guardar en caché para acceso rápido
          case CacheRepository.set_product(product) do
            :ok ->
              Logger.info("Producto creado exitosamente: #{product.id}")
              {:ok, product}

            {:error, cache_error} ->
              # El producto está en DB, pero falló el caché
              # Logueamos el error pero retornamos éxito
              Logger.warning(
                "Producto #{product.id} guardado en DB pero falló caché: #{inspect(cache_error)}"
              )

              {:ok, product}
          end

        {:error, reason} = error ->
          Logger.error("Error al guardar producto: #{inspect(reason)}")
          error
      end
    end
  end

  @doc """
  Obtiene un producto por su ID usando estrategia cache-first.

  Esta función implementa el patrón cache-aside:
  1. Primero intenta obtener el producto del caché Redis
  2. Si hay cache miss, consulta PostgreSQL
  3. Si encuentra el producto en DB, actualiza el caché
  4. Retorna el producto encontrado

  ## Parámetros

  - `product_id` - UUID del producto a buscar

  ## Retorno

  - `{:ok, product}` - Producto encontrado
  - `{:error, :product_not_found}` - El producto no existe
  - `{:error, reason}` - Error de base de datos o caché

  ## Ejemplo

      iex> ProductService.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", ...}}

      iex> ProductService.get_by_id("non-existent-id")
      {:error, :product_not_found}

  ## Notas de rendimiento

  - Cache hit: ~1ms (Redis)
  - Cache miss: ~5-10ms (PostgreSQL + actualización de caché)
  """
  @spec get_by_id(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_by_id(product_id) when is_binary(product_id) do
    # Intentar obtener del caché primero
    case CacheRepository.get_product_by_id(product_id) do
      {:ok, product} ->
        Logger.debug("Cache hit para producto: #{product_id}")
        {:ok, product}

      {:error, :not_found} ->
        # Cache miss - consultar base de datos
        Logger.debug("Cache miss para producto: #{product_id}, consultando DB")
        fetch_from_db_and_cache(product_id)

      {:error, :product_not_found_in_cache} ->
        # Cache miss - consultar base de datos
        Logger.debug("Cache miss para producto: #{product_id}, consultando DB")
        fetch_from_db_and_cache(product_id)

      {:error, reason} ->
        # Error de caché - intentar con DB como fallback
        Logger.warning("Error de caché para producto #{product_id}: #{inspect(reason)}, usando DB")
        fetch_from_db_and_cache(product_id)
    end
  end

  # ============================================================================
  # Funciones privadas de validación
  # ============================================================================

  @spec validate_name(map()) :: :ok | {:error, :invalid_name} |  {:error, :name_required}
  defp validate_name(%{name: name}) when is_binary(name) and byte_size(name) > 0, do: :ok
  defp validate_name(%{name: _}), do: {:error, :invalid_naem}
  defp validate_name(_), do: {:error, :name_required}

  @spec validate_stock(map()) :: :ok | {:error, :invalid_stock}
  defp validate_stock(%{stock: stock}) when is_integer(stock) and stock >= 0, do: :ok
  defp validate_stock(%{stock: _}), do: {:error, :invalid_stock}
  defp validate_stock(_), do: :ok

  @spec validate_price(map()) :: :ok | {:error, :invalid_price}
  defp validate_price(%{price:  price}) when is_number(price) and price > 0, do: :ok
  defp validate_price(%{price: _}), do: {:error, :invalid_price}
  defp validate_price(_), do: :ok

  # ============================================================================
  # Funciones privadas de caché
  # ============================================================================

  @spec fetch_from_db_and_cache(String.t()) :: {:ok, Product.t()} | {:error, term()}
  defp fetch_from_db_and_cache(product_id) do
    case ProductRepository.get_by_id(product_id) do
      {:ok, product} ->
        # Actualizar caché para futuras consultas
        case CacheRepository.set_product(product) do
          :ok ->
            Logger.debug("Producto #{product_id} cargado en caché desde DB")

          {:error, cache_error} ->
            Logger.warning(
              "No se pudo actualizar caché para producto #{product_id}: #{inspect(cache_error)}"
            )
        end

        {:ok, product}

      {:error, :not_found} ->
        {:error, :product_not_found}

      {:error, reason} = error ->
        Logger.error("Error al obtener producto #{product_id} de DB: #{inspect(reason)}")
        error
    end
  end
end

defmodule FlashSales.Services.OrderWorker do
  @moduledoc """
  GenServer que procesa órdenes de la cola de forma asíncrona.

  Este worker implementa el patrón de procesamiento confiable de mensajes:
  1. Obtiene jobs de la cola Redis (BRPOPLPUSH: pending → processing)
  2. Procesa cada orden dentro de una transacción Ecto
  3. Confirma la orden y decrementa stock en DB
  4. Hace ACK del job si todo sale bien
  5. En caso de fallo, hace rollback del stock en caché y marca la orden como FAILED

  ## Arquitectura

  El worker corre como un proceso OTP supervisado que continuamente
  consume mensajes de la cola. Utiliza `handle_info/2` para el loop
  de procesamiento, permitiendo que el proceso responda a otros mensajes.

  ## Garantías de procesamiento

  - **At-least-once delivery**: Los jobs permanecen en `processing` hasta ACK
  - **Transacciones ACID**: Cambios en DB son atómicos con SELECT FOR UPDATE
  - **Rollback automático**: Fallas restauran el stock en caché
  - **Recuperación de jobs**: Jobs atascados pueden recuperarse

  ## Configuración

  El worker puede configurarse con:
  - `:poll_interval` - Intervalo entre intentos de obtener jobs (default: 1000ms)
  - `:name` - Nombre del proceso (default: __MODULE__)

  ## Ejemplo de uso

      # Iniciar el worker (normalmente desde el supervisor)
      {:ok, pid} = OrderWorker.start_link([])

      # El worker automáticamente comienza a procesar órdenes
  """

  use GenServer

  alias FlashSales.Domain.QueueOrder
  alias FlashSales.Adapters.Postgres.{ProductRepository, OrderRepository}
  alias FlashSales.Adapters.Redis.{CacheRepository, QueueRepository}

  require Logger

  # Intervalo de polling por defecto (1 segundo)
  @default_poll_interval 1_000

  # ============================================================================
  # API Pública
  # ============================================================================

  @doc """
  Inicia el worker de procesamiento de órdenes.

  ## Opciones

  - `:name` - Nombre del proceso GenServer (default: `#{__MODULE__}`)
  - `:poll_interval` - Intervalo en ms entre intentos de obtener jobs (default: 1000)

  ## Ejemplo

      # Iniciar con nombre por defecto
      {:ok, pid} = OrderWorker.start_link([])

      # Iniciar con nombre personalizado
      {:ok, pid} = OrderWorker.start_link(name: :order_worker_1)

      # Iniciar con intervalo personalizado
      {:ok, pid} = OrderWorker.start_link(poll_interval: 500)
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc """
  Detiene el worker de forma ordenada.

  ## Parámetros

  - `server` - PID o nombre del proceso (default: `#{__MODULE__}`)

  ## Ejemplo

      OrderWorker.stop()
      OrderWorker.stop(:order_worker_1)
  """
  @spec stop(GenServer.server()) :: :ok
  def stop(server \\ __MODULE__) do
    GenServer.stop(server, :normal)
  end

  # ============================================================================
  # Callbacks de GenServer
  # ============================================================================

  @impl true
  @doc false
  def init(opts) do
    poll_interval = Keyword.get(opts, :poll_interval, @default_poll_interval)
    
    # Extraer el número del worker del nombre para usar su conexión Redis dedicada
    worker_name = Keyword.get(opts, :name, __MODULE__)
    worker_num = case Atom.to_string(worker_name) do
      "order_worker_" <> num -> String.to_integer(num)
      _ -> 1
    end
    
    redis_conn = :"redix_worker_#{worker_num}"

    state = %{
      poll_interval: poll_interval,
      processing: false,
      processed_count: 0,
      failed_count: 0,
      redis_conn: redis_conn
    }

    Logger.info("OrderWorker #{worker_num} iniciado (Redis: #{redis_conn})")

    # Programar el primer ciclo de procesamiento
    schedule_process(0)

    {:ok, state}
  end

  @impl true
  @doc false
  def handle_info(:process, %{processing: true} = state) do
    # Ya estamos procesando, ignorar
    {:noreply, state}
  end

  @impl true
  def handle_info(:process, state) do
    new_state = %{state | processing: true}
    redis_conn = state.redis_conn

    # Intentar obtener y procesar un job de la cola usando conexión dedicada
    final_state =
      case QueueRepository.get(redis_conn) do
        {:ok, queue_order, raw} ->
          Logger.debug("Job obtenido de la cola: #{queue_order.order_id}")
          process_order(queue_order, raw, new_state)

        {:error, :timeout} ->
          # No hay jobs disponibles, continuar esperando
          Logger.debug("No hay jobs en la cola, esperando...")
          new_state

        {:error, :empty} ->
          # Cola vacía
          Logger.debug("Cola vacía, esperando...")
          new_state

        {:error, reason} ->
          Logger.error("Error al obtener job de la cola: #{inspect(reason)}")
          new_state
      end

    # Programar siguiente ciclo de procesamiento
    schedule_process(final_state.poll_interval)

    {:noreply, %{final_state | processing: false}}
  end

  @impl true
  def handle_info(msg, state) do
    Logger.warning("OrderWorker recibió mensaje inesperado: #{inspect(msg)}")
    {:noreply, state}
  end

  @impl true
  @doc false
  def terminate(reason, state) do
    Logger.info(
      "OrderWorker terminando. Razón: #{inspect(reason)}. " <>
        "Procesados: #{state.processed_count}, Fallidos: #{state.failed_count}"
    )

    :ok
  end

  # ============================================================================
  # Funciones privadas de procesamiento
  # ============================================================================

  @spec schedule_process(non_neg_integer()) :: reference()
  defp schedule_process(delay) do
    Process.send_after(self(), :process, delay)
  end

  @spec process_order(QueueOrder.t(), String.t(), map()) :: map()
  defp process_order(queue_order, raw, state) do
    Logger.info("Procesando orden #{queue_order.order_id}")

    case execute_order_transaction(queue_order) do
      :ok ->
        # Éxito - hacer ACK del job
        case QueueRepository.ack(raw) do
          :ok ->
            Logger.info("Orden #{queue_order.order_id} procesada y confirmada exitosamente")

          {:error, ack_error} ->
            Logger.error("Error al hacer ACK de orden #{queue_order.order_id}: #{inspect(ack_error)}")
        end

        %{state | processed_count: state.processed_count + 1}

      {:error, reason} ->
        Logger.error("Error al procesar orden #{queue_order.order_id}: #{inspect(reason)}")

        # Rollback del stock en caché
        rollback_cache_stock(queue_order.product_id, queue_order.quantity)

        # Marcar orden como FAILED
        mark_order_failed(queue_order.order_id)

        # Hacer ACK para remover de processing (el job falló definitivamente)
        case QueueRepository.ack(raw) do
          :ok ->
            Logger.debug("Job fallido removido de processing")

          {:error, ack_error} ->
            Logger.error("Error al hacer ACK de job fallido: #{inspect(ack_error)}")
        end

        %{state | failed_count: state.failed_count + 1}
    end
  end

  @spec execute_order_transaction(QueueOrder.t()) :: :ok | {:error, term()}
  defp execute_order_transaction(queue_order) do
    # Ejecutar dentro de una transacción Ecto
    FlashSales.Repo.transaction(fn ->
      # Paso 1: Obtener producto con bloqueo FOR UPDATE
      case get_product_with_lock(queue_order.product_id) do
        {:ok, product} ->
          # Paso 2: Validar stock disponible
          case validate_stock(product, queue_order.quantity) do
            :ok ->
              # Paso 3: Actualizar estado de orden a CONFIRMED
              case confirm_order(queue_order.order_id) do
                :ok ->
                  # Paso 4: Decrementar stock en DB
                  case decrement_db_stock(queue_order.product_id, queue_order.quantity) do
                    :ok ->
                      Logger.info(
                        "Transacción completada para orden #{queue_order.order_id}"
                      )

                      :ok

                    {:error, reason} ->
                      Logger.error("Error al decrementar stock en DB: #{inspect(reason)}")
                      FlashSales.Repo.rollback(reason)
                  end

                {:error, reason} ->
                  Logger.error("Error al confirmar orden: #{inspect(reason)}")
                  FlashSales.Repo.rollback(reason)
              end

            {:error, reason} ->
              Logger.warning(
                "Stock insuficiente para orden #{queue_order.order_id}: #{inspect(reason)}"
              )

              FlashSales.Repo.rollback(reason)
          end

        {:error, reason} ->
          Logger.error("Error al obtener producto con lock: #{inspect(reason)}")
          FlashSales.Repo.rollback(reason)
      end
    end)
    |> case do
      {:ok, :ok} -> :ok
      {:ok, result} -> result
      {:error, reason} -> {:error, reason}
    end
  end

  @spec get_product_with_lock(String.t()) :: {:ok, map()} | {:error, term()}
  defp get_product_with_lock(product_id) do
    # Usar SELECT FOR UPDATE para bloquear el registro
    # Esto previene condiciones de carrera entre workers
    ProductRepository.get_by_id_for_update(product_id)
  end

  @spec validate_stock(map(), pos_integer()) :: :ok | {:error, :insufficient_stock}
  defp validate_stock(product, quantity) do
    if product.stock >= quantity do
      :ok
    else
      {:error, :insufficient_stock}
    end
  end

  @spec confirm_order(String.t()) :: :ok | {:error, term()}
  defp confirm_order(order_id) do
    OrderRepository.set_status(order_id, "CONFIRMED")
  end

  @spec decrement_db_stock(String.t(), pos_integer()) :: :ok | {:error, term()}
  defp decrement_db_stock(product_id, quantity) do
    ProductRepository.rest_stock_product(product_id, quantity)
  end

  # ============================================================================
  # Funciones privadas de rollback y manejo de errores
  # ============================================================================

  @spec rollback_cache_stock(String.t(), pos_integer()) :: :ok | {:error, term()}
  defp rollback_cache_stock(product_id, quantity) do
    case CacheRepository.sum_stock_product(product_id, quantity) do
      :ok ->
        Logger.info("Rollback de stock en caché exitoso: producto #{product_id}, +#{quantity}")
        :ok

      {:error, reason} ->
        Logger.error(
          "Error en rollback de stock en caché para producto #{product_id}: #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  @spec mark_order_failed(String.t()) :: :ok | {:error, term()}
  defp mark_order_failed(order_id) do
    case OrderRepository.set_status(order_id, "FAILED") do
      :ok ->
        Logger.info("Orden #{order_id} marcada como FAILED")
        :ok

      {:error, reason} ->
        Logger.error("Error al marcar orden #{order_id} como FAILED: #{inspect(reason)}")
        {:error, reason}
    end
  end
end

defmodule FlashSales.Services.OrderWorker do
  @moduledoc """
  GenServer that processes orders from the queue asynchronously.

  This worker implements the reliable message processing pattern:
  1. Gets jobs from the Redis queue (BRPOPLPUSH: pending → processing)
  2. Processes each order within an Ecto transaction
  3. Confirms the order and decrements stock in DB
  4. ACKs the job if everything succeeds
  5. On failure, rolls back stock in cache and marks the order as FAILED

  ## Architecture

  The worker runs as a supervised OTP process that continuously
  consumes messages from the queue. It uses `handle_info/2` for the
  processing loop, allowing the process to respond to other messages.

  ## Processing guarantees

  - **At-least-once delivery**: Jobs remain in `processing` until ACK
  - **ACID transactions**: DB changes are atomic with SELECT FOR UPDATE
  - **Automatic rollback**: Failures restore stock in cache
  - **Job recovery**: Stuck jobs can be recovered

  ## Configuration

  The worker can be configured with:
  - `:poll_interval` - Interval between job fetch attempts (default: 1000ms)
  - `:name` - Process name (default: __MODULE__)

  ## Usage example

      # Start the worker (normally from the supervisor)
      {:ok, pid} = OrderWorker.start_link([])

      # The worker automatically starts processing orders
  """

  use GenServer

  alias FlashSales.Domain.QueueOrder
  alias FlashSales.Adapters.Postgres.{ProductRepository, OrderRepository}
  alias FlashSales.Adapters.Redis.{CacheRepository, QueueRepository}

  require Logger

  # Default polling interval (1 second)
  @default_poll_interval 1_000

  # ============================================================================
  # Public API
  # ============================================================================

  @doc """
  Starts the order processing worker.

  ## Options

  - `:name` - GenServer process name (default: `#{__MODULE__}`)
  - `:poll_interval` - Interval in ms between job fetch attempts (default: 1000)

  ## Example

      # Start with default name
      {:ok, pid} = OrderWorker.start_link([])

      # Start with custom name
      {:ok, pid} = OrderWorker.start_link(name: :order_worker_1)

      # Start with custom interval
      {:ok, pid} = OrderWorker.start_link(poll_interval: 500)
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc """
  Stops the worker gracefully.

  ## Parameters

  - `server` - PID or process name (default: `#{__MODULE__}`)

  ## Example

      OrderWorker.stop()
      OrderWorker.stop(:order_worker_1)
  """
  @spec stop(GenServer.server()) :: :ok
  def stop(server \\ __MODULE__) do
    GenServer.stop(server, :normal)
  end

  # ============================================================================
  # GenServer callbacks
  # ============================================================================

  @impl true
  @doc false
  def init(opts) do
    poll_interval = Keyword.get(opts, :poll_interval, @default_poll_interval)

    # Extract worker number from name to use its dedicated Redis connection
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

    Logger.info("OrderWorker #{worker_num} started (Redis: #{redis_conn})")

    # Schedule the first processing cycle
    schedule_process(0)

    {:ok, state}
  end

  @impl true
  @doc false
  def handle_info(:process, %{processing: true} = state) do
    # Already processing, ignore
    {:noreply, state}
  end

  @impl true
  def handle_info(:process, state) do
    new_state = %{state | processing: true}
    redis_conn = state.redis_conn

    # Try to get and process a job from the queue using dedicated connection
    final_state =
      case QueueRepository.get(redis_conn) do
        {:ok, queue_order, raw} ->
          Logger.debug("Job obtained from queue: #{queue_order.order_id}")
          process_order(queue_order, raw, new_state)

        {:error, :timeout} ->
          # No jobs available, continue waiting
          Logger.debug("No jobs in queue, waiting...")
          new_state

        {:error, :empty} ->
          # Empty queue
          Logger.debug("Queue empty, waiting...")
          new_state

        {:error, reason} ->
          Logger.error("Error getting job from queue: #{inspect(reason)}")
          new_state
      end

    # Schedule next processing cycle
    schedule_process(final_state.poll_interval)

    {:noreply, %{final_state | processing: false}}
  end

  @impl true
  def handle_info(msg, state) do
    Logger.warning("OrderWorker received unexpected message: #{inspect(msg)}")
    {:noreply, state}
  end

  @impl true
  @doc false
  def terminate(reason, state) do
    Logger.info(
      "OrderWorker terminating. Reason: #{inspect(reason)}. " <>
        "Processed: #{state.processed_count}, Failed: #{state.failed_count}"
    )

    :ok
  end

  # ============================================================================
  # Private processing functions
  # ============================================================================

  @spec schedule_process(non_neg_integer()) :: reference()
  defp schedule_process(delay) do
    Process.send_after(self(), :process, delay)
  end

  @spec process_order(QueueOrder.t(), String.t(), map()) :: map()
  defp process_order(queue_order, raw, state) do
    Logger.info("Processing order #{queue_order.order_id}")

    case execute_order_transaction(queue_order) do
      :ok ->
        # Success - ACK the job
        case QueueRepository.ack(raw) do
          :ok ->
            Logger.info("Order #{queue_order.order_id} processed and confirmed successfully")

          {:error, ack_error} ->
            Logger.error("Error ACKing order #{queue_order.order_id}: #{inspect(ack_error)}")
        end

        %{state | processed_count: state.processed_count + 1}

      {:error, reason} ->
        Logger.error("Error processing order #{queue_order.order_id}: #{inspect(reason)}")

        # Rollback stock in cache
        rollback_cache_stock(queue_order.product_id, queue_order.quantity)

        # Mark order as FAILED
        mark_order_failed(queue_order.order_id)

        # ACK to remove from processing (the job failed definitively)
        case QueueRepository.ack(raw) do
          :ok ->
            Logger.debug("Failed job removed from processing")

          {:error, ack_error} ->
            Logger.error("Error ACKing failed job: #{inspect(ack_error)}")
        end

        %{state | failed_count: state.failed_count + 1}
    end
  end

  @spec execute_order_transaction(QueueOrder.t()) :: :ok | {:error, term()}
  defp execute_order_transaction(queue_order) do
    # Execute within an Ecto transaction
    FlashSales.Repo.transaction(fn ->
      # Step 1: Get product with FOR UPDATE lock
      case get_product_with_lock(queue_order.product_id) do
        {:ok, product} ->
          # Step 2: Validate available stock
          case validate_stock(product, queue_order.quantity) do
            :ok ->
              # Step 3: Update order status to CONFIRMED
              case confirm_order(queue_order.order_id) do
                :ok ->
                  # Step 4: Decrement stock in DB
                  case decrement_db_stock(queue_order.product_id, queue_order.quantity) do
                    :ok ->
                      Logger.info(
                        "Transaction completed for order #{queue_order.order_id}"
                      )

                      :ok

                    {:error, reason} ->
                      Logger.error("Error decrementing stock in DB: #{inspect(reason)}")
                      FlashSales.Repo.rollback(reason)
                  end

                {:error, reason} ->
                  Logger.error("Error confirming order: #{inspect(reason)}")
                  FlashSales.Repo.rollback(reason)
              end

            {:error, reason} ->
              Logger.warning(
                "Insufficient stock for order #{queue_order.order_id}: #{inspect(reason)}"
              )

              FlashSales.Repo.rollback(reason)
          end

        {:error, reason} ->
          Logger.error("Error getting product with lock: #{inspect(reason)}")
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
    # Use SELECT FOR UPDATE to lock the record
    # This prevents race conditions between workers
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
  # Private rollback and error handling functions
  # ============================================================================

  @spec rollback_cache_stock(String.t(), pos_integer()) :: :ok | {:error, term()}
  defp rollback_cache_stock(product_id, quantity) do
    case CacheRepository.sum_stock_product(product_id, quantity) do
      :ok ->
        Logger.info("Cache stock rollback successful: product #{product_id}, +#{quantity}")
        :ok

      {:error, reason} ->
        Logger.error(
          "Error in cache stock rollback for product #{product_id}: #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  @spec mark_order_failed(String.t()) :: :ok | {:error, term()}
  defp mark_order_failed(order_id) do
    case OrderRepository.set_status(order_id, "FAILED") do
      :ok ->
        Logger.info("Order #{order_id} marked as FAILED")
        :ok

      {:error, reason} ->
        Logger.error("Error marking order #{order_id} as FAILED: #{inspect(reason)}")
        {:error, reason}
    end
  end
end

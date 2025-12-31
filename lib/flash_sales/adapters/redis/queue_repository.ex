defmodule FlashSales.Adapters.Redis.QueueRepository do
  @moduledoc """
  Queue repository implementation using Redis.

  This module implements the `FlashSales.Ports.QueueRepository` behaviour
  using Redix as the Redis client. It provides a FIFO queue
  with acknowledgment for asynchronous order processing.

  ## Queue architecture

  The queue uses two lists in Redis:

  - `queue:pending` - Orders waiting to be processed (LPUSH)
  - `queue:processing` - Orders currently being processed (BRPOPLPUSH)

  ## Processing flow

  ```
  ┌─────────────┐    LPUSH     ┌─────────────┐
  │   Client    │ ──────────▶  │   pending   │
  └─────────────┘              └─────────────┘
                                     │
                               BRPOPLPUSH (2s timeout)
                                     │
                                     ▼
                               ┌─────────────┐
                               │ processing  │
                               └─────────────┘
                                     │
                    ┌────────────────┼────────────────┐
                    │                │                │
                 Success          Failure         Timeout
                    │                │                │
                 LREM             Retry         recover_stuck_jobs
                    │                │                │
                    ▼                ▼                ▼
               Completed       Re-enqueue      Move to pending
  ```

  ## Configuration

  The Redix process must be registered with the name `:redix`.

  ## Usage example

      iex> queue_order = QueueOrder.new(%{order_id: "uuid", product_id: "uuid", ...})
      iex> QueueRepository.send(queue_order)
      :ok

      iex> {:ok, queue_order, raw} = QueueRepository.get()
      iex> # ... process order ...
      iex> QueueRepository.ack(raw)
      :ok
  """

  @behaviour FlashSales.Ports.QueueRepository

  alias FlashSales.Domain.QueueOrder

  # Queue names in Redis
  @pending_queue "queue:pending"
  @processing_queue "queue:processing"

  # Timeout for BRPOPLPUSH in seconds (longer for Redis Cloud)
  @pop_timeout 5

  @doc """
  Enqueues an order for asynchronous processing.

  The order is serialized to JSON and added to the beginning of the
  `queue:pending` queue using LPUSH. This implements a FIFO pattern
  when combined with BRPOPLPUSH.

  ## Parameters

  - `queue_order` - `%QueueOrder{}` struct with the job data

  ## Return

  - `:ok` - The order was enqueued successfully
  - `{:error, :serialization_failed}` - Error serializing to JSON
  - `{:error, reason}` - Redis error when enqueuing

  ## Example

      iex> queue_order = %QueueOrder{
      ...>   order_id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   quantity: 2,
      ...>   created_at: DateTime.utc_now()
      ...> }
      iex> QueueRepository.send(queue_order)
      :ok
  """
  @impl true
  @spec send(QueueOrder.t()) :: :ok | {:error, term()}
  def send(%QueueOrder{} = queue_order) do
    case QueueOrder.to_json(queue_order) do
      {:ok, json} ->
        case Redix.command(:redix, ["LPUSH", @pending_queue, json]) do
          {:ok, _length} ->
            :ok

          {:error, reason} ->
            {:error, reason}
        end

      {:error, _reason} ->
        {:error, :serialization_failed}
    end
  end

  @doc """
  Gets the next order from the queue for processing.

  Uses BRPOPLPUSH to atomically move the order from
  `queue:pending` to `queue:processing`. This operation is
  blocking with a timeout of #{@pop_timeout} seconds.

  ## Return

  - `{:ok, queue_order, raw}` - Order obtained successfully
    - `queue_order` - Deserialized `%QueueOrder{}` struct
    - `raw` - Original JSON string (needed for `ack/1`)
  - `{:error, :timeout}` - No orders available (timeout reached)
  - `{:error, :deserialization_failed}` - Error deserializing JSON
  - `{:error, reason}` - Redis error

  ## Example

      iex> QueueRepository.get()
      {:ok, %QueueOrder{order_id: "...", ...}, "{\"order_id\":\"...\"}"}

  ## Implementation notes

  - BRPOPLPUSH guarantees that the order is not lost if the worker fails
  - The `raw` value must be preserved exactly to perform `ack/1`
  - If the timeout expires, returns `{:error, :timeout}`
  """
  @impl true
  @spec get(atom()) :: {:ok, QueueOrder.t(), String.t()} | {:error, term()}
  def get(redis_conn \\ :redix) do
    # Command timeout must be greater than BRPOPLPUSH timeout (5s) + margin
    case Redix.command(redis_conn, ["BRPOPLPUSH", @pending_queue, @processing_queue, @pop_timeout], timeout: 10_000) do
      {:ok, nil} ->
        {:error, :timeout}

      {:ok, raw} when is_binary(raw) ->
        case QueueOrder.from_json(raw) do
          {:ok, queue_order} ->
            {:ok, queue_order, raw}

          {:error, _reason} ->
            {:error, :deserialization_failed}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Confirms the successful processing of an order.

  Removes the order from the `queue:processing` list using LREM
  after the worker has processed it correctly.

  ## Parameters

  - `raw` - Original JSON string of the order (obtained from `get/0`)

  ## Return

  - `:ok` - The order was removed successfully
  - `{:error, reason}` - Redis error when confirming

  ## Example

      iex> {:ok, queue_order, raw} = QueueRepository.get()
      iex> # ... process order successfully ...
      iex> QueueRepository.ack(raw)
      :ok

  ## Implementation notes

  - LREM count=1 removes the first occurrence of the value
  - If the value does not exist, LREM returns 0 (not an error)
  """
  @impl true
  @spec ack(String.t()) :: :ok | {:error, term()}
  def ack(raw) when is_binary(raw) do
    case Redix.command(:redix, ["LREM", @processing_queue, 1, raw]) do
      {:ok, _removed_count} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Recovers stuck orders in processing.

  Searches for orders in the `queue:processing` list that have been there
  longer than the specified time and returns them to the `queue:pending`
  queue to be reprocessed.

  ## Parameters

  - `timeout_ms` - Maximum time in milliseconds that an order can
    be in `processing` before being considered stuck

  ## Return

  - `:ok` - Recovery completed (may not have moved any orders)
  - `{:error, reason}` - Error during recovery

  ## Example

      iex> # Recover orders stuck for more than 5 minutes (300,000 ms)
      iex> QueueRepository.recover_stuck_jobs(300_000)
      :ok

  ## Algorithm

  1. Gets all orders in `queue:processing` with LRANGE
  2. For each order, checks if `created_at` + timeout < now
  3. If stuck:
     - Removes from `queue:processing` with LREM
     - Re-enqueues in `queue:pending` with LPUSH

  ## Use cases

  - Worker that crashes without calling `ack/1`
  - Processing timeout exceeded
  - System restart

  ## Implementation notes

  This function should be executed periodically (e.g.: every minute)
  by a supervisor process or a GenServer with `:timer.send_interval/2`.
  """
  @impl true
  @spec recover_stuck_jobs(pos_integer()) :: :ok | {:error, term()}
  def recover_stuck_jobs(timeout_ms) when is_integer(timeout_ms) and timeout_ms > 0 do
    case Redix.command(:redix, ["LRANGE", @processing_queue, 0, -1]) do
      {:ok, jobs} when is_list(jobs) ->
        now = DateTime.utc_now()
        timeout_seconds = div(timeout_ms, 1000)

        Enum.each(jobs, fn raw ->
          recover_if_stuck(raw, now, timeout_seconds)
        end)

        :ok

      {:ok, _} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  # ============================================================================
  # Private helper functions
  # ============================================================================

  # Checks if a job is stuck and recovers it if necessary
  @spec recover_if_stuck(String.t(), DateTime.t(), integer()) :: :ok
  defp recover_if_stuck(raw, now, timeout_seconds) do
    case QueueOrder.from_json(raw) do
      {:ok, queue_order} ->
        if is_stuck?(queue_order, now, timeout_seconds) do
          move_to_pending(raw)
        end

        :ok

      {:error, _reason} ->
        # If we can't deserialize, we move it to pending anyway
        # so it can be reprocessed or fail in a controlled manner
        move_to_pending(raw)
        :ok
    end
  end

  # Checks if a job has exceeded the timeout
  @spec is_stuck?(QueueOrder.t(), DateTime.t(), integer()) :: boolean()
  defp is_stuck?(%QueueOrder{created_at: nil}, _now, _timeout_seconds), do: true

  defp is_stuck?(%QueueOrder{created_at: created_at}, now, timeout_seconds) do
    diff = DateTime.diff(now, created_at, :second)
    diff > timeout_seconds
  end

  # Moves a job from processing to pending
  @spec move_to_pending(String.t()) :: :ok | {:error, term()}
  defp move_to_pending(raw) do
    # First remove from processing
    case Redix.command(:redix, ["LREM", @processing_queue, 1, raw]) do
      {:ok, removed} when removed > 0 ->
        # Only re-enqueue if we actually removed it
        case Redix.command(:redix, ["LPUSH", @pending_queue, raw]) do
          {:ok, _length} -> :ok
          {:error, reason} -> {:error, reason}
        end

      {:ok, 0} ->
        # The job was no longer in processing (possibly already processed)
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end
end

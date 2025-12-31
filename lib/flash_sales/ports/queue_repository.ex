defmodule FlashSales.Ports.QueueRepository do
  @moduledoc """
  Behaviour that defines the contract for the queue repository.

  This module establishes the necessary operations to manage
  the order processing queue. It implements a FIFO pattern
  with acknowledgment to guarantee that no order is lost.

  ## Queue architecture

  The queue uses two lists in Redis:

  - `pending` - Orders waiting to be processed
  - `processing` - Orders currently being processed

  ## Processing flow

  1. `send/1` - Adds order to the `pending` queue
  2. `get/0` - Moves order from `pending` to `processing` (BRPOPLPUSH)
  3. `ack/1` - Removes order from `processing` after success
  4. In case of failure, the order remains in `processing`
  5. `recover_stuck_jobs/1` - Returns old orders to `pending`

  ## Required functions

  - `send/1` - Enqueues an order for processing
  - `get/0` - Gets the next order to process
  - `ack/1` - Confirms successful processing
  - `recover_stuck_jobs/1` - Recovers stuck orders

  ## Implementation example

      defmodule FlashSales.Adapters.RedisQueueRepository do
        @behaviour FlashSales.Ports.QueueRepository

        @impl true
        def send(queue_order), do: # implementation with LPUSH
      end
  """

  alias FlashSales.Domain.QueueOrder

  @doc """
  Enqueues an order for asynchronous processing.

  The order is added to the end of the `pending` queue following
  the FIFO (First In, First Out) pattern.

  ## Parameters

  - `queue_order` - `%QueueOrder{}` struct with the job data

  ## Return

  - `:ok` - The order was enqueued successfully
  - `{:error, reason}` - Error enqueuing the order

  ## Example

      iex> queue_order = %QueueOrder{
      ...>   order_id: order_uuid,
      ...>   product_id: product_uuid,
      ...>   user_id: user_uuid,
      ...>   quantity: 2,
      ...>   created_at: DateTime.utc_now()
      ...> }
      iex> QueueRepository.send(queue_order)
      :ok
  """
  @callback send(queue_order :: QueueOrder.t()) :: :ok | {:error, term()}

  @doc """
  Gets the next order from the queue to process.

  Uses BRPOPLPUSH (or BLMOVE in Redis 6.2+) to atomically move
  the order from `pending` to `processing`. This operation is blocking
  and will wait until an order is available.

  ## Return

  - `{:ok, queue_order, raw}` - Order obtained successfully
    - `queue_order` - Deserialized `%QueueOrder{}` struct
    - `raw` - Original JSON string (needed for `ack/1`)
  - `{:error, :timeout}` - No orders available (timeout)
  - `{:error, reason}` - Error getting the order

  ## Example

      iex> QueueRepository.get()
      {:ok, %QueueOrder{order_id: "...", ...}, "{\"order_id\":\"...\"}"}

  ## Implementation notes

  The `raw` value must be preserved exactly as received from Redis
  to be able to do `ack/1` correctly using LREM.
  """
  @callback get(redis_conn :: atom()) :: {:ok, QueueOrder.t(), raw :: String.t()} | {:error, term()}

  @doc """
  Confirms successful processing of an order.

  Removes the order from the `processing` list after
  the worker has processed it correctly.

  ## Parameters

  - `raw` - Original JSON string of the order (obtained from `get/0`)

  ## Return

  - `:ok` - The order was removed successfully
  - `{:error, reason}` - Error confirming the order

  ## Example

      iex> {:ok, queue_order, raw} = QueueRepository.get()
      iex> # ... process order ...
      iex> QueueRepository.ack(raw)
      :ok

  ## Implementation notes

  Uses LREM to remove the exact element from the `processing` list.
  """
  @callback ack(raw :: String.t()) :: :ok | {:error, term()}

  @doc """
  Recovers stuck orders in processing.

  Searches for orders in the `processing` list that have been there
  longer than the specified time and returns them to the `pending`
  queue to be reprocessed.

  ## Parameters

  - `timeout` - Maximum time in milliseconds that an order can
    be in `processing` before being considered stuck

  ## Return

  - `:ok` - Recovery completed (may not have moved any orders)
  - `{:error, reason}` - Error during recovery

  ## Example

      iex> # Recover orders stuck for more than 5 minutes
      iex> QueueRepository.recover_stuck_jobs(300_000)
      :ok

  ## Use cases

  - Worker that crashes without doing `ack/1`
  - Processing timeout exceeded
  - System restart

  ## Implementation notes

  This function should be executed periodically (e.g., every minute)
  by a supervisor process to guarantee that no orders are lost.
  """
  @callback recover_stuck_jobs(timeout :: pos_integer()) :: :ok | {:error, term()}
end

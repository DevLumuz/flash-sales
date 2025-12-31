defmodule FlashSales.Ports.OrderRepository do
  @moduledoc """
  Behaviour that defines the contract for the order repository.

  This module establishes the necessary operations to manage
  purchase orders in the flash sales system. Orders follow
  a lifecycle: PENDING → CONFIRMED | FAILED.

  ## Order states

  - `PENDING` - Order created, waiting for processing
  - `CONFIRMED` - Order processed successfully
  - `FAILED` - Order failed during processing

  ## Required functions

  - `create/1` - Creates a new order
  - `get_by_id/1` - Gets an order by its ID
  - `update/1` - Updates an existing order
  - `set_status/2` - Changes an order's status

  ## Implementation example

      defmodule FlashSales.Adapters.PostgresOrderRepository do
        @behaviour FlashSales.Ports.OrderRepository

        @impl true
        def create(order), do: # implementation
      end
  """

  alias FlashSales.Domain.Order

  @doc """
  Creates a new order in the repository.

  The order is initially created with PENDING status and will be processed
  asynchronously by the workers.

  ## Parameters

  - `order` - `%Order{}` struct with the order data

  ## Return

  - `:ok` - Order was created successfully
  - `{:error, reason}` - Error creating the order

  ## Example

      iex> order = %Order{
      ...>   id: uuid,
      ...>   product_id: product_uuid,
      ...>   user_id: user_uuid,
      ...>   quantity: 2,
      ...>   status: "PENDING"
      ...> }
      iex> OrderRepository.create(order)
      :ok
  """
  @callback create(order :: Order.t()) :: :ok | {:error, term()}

  @doc """
  Gets an order by its unique identifier.

  ## Parameters

  - `order_id` - UUID of the order to find

  ## Return

  - `{:ok, order}` - Order found
  - `{:error, :not_found}` - Order doesn't exist
  - `{:error, reason}` - Error finding the order

  ## Example

      iex> OrderRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Order{id: "550e8400-e29b-41d4-a716-446655440000", status: "PENDING", ...}}
  """
  @callback get_by_id(order_id :: String.t()) :: {:ok, Order.t()} | {:error, term()}

  @doc """
  Updates an existing order in the repository.

  Allows updating all order fields except ID
  and created_at. Useful for updating multiple fields at once.

  ## Parameters

  - `order` - `%Order{}` struct with the updated data

  ## Return

  - `:ok` - Order was updated successfully
  - `{:error, :not_found}` - Order doesn't exist
  - `{:error, reason}` - Error updating the order

  ## Example

      iex> order = %Order{id: uuid, status: "CONFIRMED", ...}
      iex> OrderRepository.update(order)
      :ok
  """
  @callback update(order :: Order.t()) :: :ok | {:error, term()}

  @doc """
  Changes an order's status.

  Optimized operation to change only the status of an order
  without needing to load and update the entire struct.

  ## Parameters

  - `order_id` - Order UUID
  - `status` - New status ("PENDING", "CONFIRMED", "FAILED")

  ## Return

  - `:ok` - Status was updated successfully
  - `{:error, :not_found}` - Order doesn't exist
  - `{:error, :invalid_status}` - Invalid status
  - `{:error, reason}` - Error updating status

  ## Example

      iex> OrderRepository.set_status("550e8400-e29b-41d4-a716-446655440000", "CONFIRMED")
      :ok
  """
  @callback set_status(order_id :: String.t(), status :: String.t()) :: :ok | {:error, term()}
end

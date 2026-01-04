defmodule FlashSales.Adapters.Postgres.OrderRepository do
  @moduledoc """
  PostgreSQL implementation of the order repository.

  This module implements the `FlashSales.Ports.OrderRepository` behaviour
  using Ecto to interact with the PostgreSQL database.

  ## Features

  - Complete CRUD operations for orders
  - Lifecycle state management (PENDING → CONFIRMED | FAILED)
  - Automatic conversion between domain entities and DB records

  ## Order lifecycle

  1. `create/1` - Creates the order with PENDING status
  2. Worker processes the order asynchronously
  3. `set_status/2` - Updates to CONFIRMED or FAILED based on result

  ## Usage

      alias FlashSales.Adapters.Postgres.OrderRepository

      # Create an order
      order = %Order{
        id: UUID.uuid4(),
        product_id: "product-uuid",
        user_id: "user-uuid",
        quantity: 2,
        status: :pending
      }
      :ok = OrderRepository.create(order)

      # Confirm the order
      :ok = OrderRepository.set_status(order.id, "CONFIRMED")

  ## Implementation notes

  - Statuses are stored as strings in the DB ('PENDING', 'CONFIRMED', 'FAILED')
  - Dates are handled with DateTime in UTC
  - Operations are idempotent when possible
  """

  @behaviour FlashSales.Ports.OrderRepository

  import Ecto.Query

  alias FlashSales.Domain.Order
  alias FlashSales.Repo

  # Valid statuses for an order
  @valid_statuses ["PENDING", "CONFIRMED", "FAILED"]

  # Helper to convert UUID string to binary for queries
  defp uuid_to_binary(uuid_string) when is_binary(uuid_string) do
    {:ok, binary} = Ecto.UUID.dump(uuid_string)
    binary
  end

  @doc """
  Creates a new order in the database.

  Inserts a record in the `orders` table with the order data.
  The order is typically created with PENDING status to be processed
  asynchronously by workers.

  ## Parameters

  - `order` - `%Order{}` struct with the order data

  ## Return

  - `:ok` - Order created successfully
  - `{:error, reason}` - Error creating the order

  ## Example

      iex> order = %Order{
      ...>   id: UUID.uuid4(),
      ...>   product_id: "product-uuid",
      ...>   user_id: "user-uuid",
      ...>   quantity: 2,
      ...>   status: :pending
      ...> }
      iex> OrderRepository.create(order)
      :ok
  """
  @impl true
  @spec create(Order.t()) :: :ok | {:error, term()}
  def create(%Order{} = order) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    order_map = %{
      id: uuid_to_binary(order.id),
      product_id: uuid_to_binary(order.product_id),
      user_id: uuid_to_binary(order.user_id),
      quantity: order.quantity,
      status: status_to_string(order.status),
      created_at: order.created_at || now,
      updated_at: order.updated_at || now
    }

    case Repo.insert_all("orders", [order_map], on_conflict: :nothing) do
      {1, _} -> :ok
      {0, _} -> {:error, :already_exists}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
    e -> {:error, e}
  end

  @doc """
  Gets an order by its ID.

  Searches for the order in the database and converts it to the
  corresponding domain struct.

  ## Parameters

  - `order_id` - UUID of the order to find

  ## Return

  - `{:ok, order}` - Order found
  - `{:error, :not_found}` - The order does not exist

  ## Example

      iex> OrderRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Order{id: "550e8400-...", status: :pending, quantity: 2}}
  """
  @impl true
  @spec get_by_id(String.t()) :: {:ok, Order.t()} | {:error, term()}
  def get_by_id(order_id) do
    uuid_binary = uuid_to_binary(order_id)

    query =
      from o in "orders",
        where: o.id == ^uuid_binary,
        select: %{
          id: o.id,
          product_id: o.product_id,
          user_id: o.user_id,
          quantity: o.quantity,
          status: o.status,
          created_at: o.created_at,
          updated_at: o.updated_at
        }

    case Repo.one(query) do
      nil -> {:error, :not_found}
      row -> {:ok, to_domain(row)}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Updates an existing order in the database.

  Updates all order fields except `id` and `created_at`.
  The `updated_at` field is automatically updated to the current time.

  ## Parameters

  - `order` - `%Order{}` struct with the updated data

  ## Return

  - `:ok` - Order updated successfully
  - `{:error, :not_found}` - The order does not exist

  ## Example

      iex> order = %Order{id: "uuid", status: :confirmed, quantity: 2}
      iex> OrderRepository.update(order)
      :ok
  """
  @impl true
  @spec update(Order.t()) :: :ok | {:error, term()}
  def update(%Order{id: order_id} = order) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(order_id)

    query =
      from o in "orders",
        where: o.id == ^uuid_binary

    updates = [
      set: [
        product_id: uuid_to_binary(order.product_id),
        user_id: uuid_to_binary(order.user_id),
        quantity: order.quantity,
        status: status_to_string(order.status),
        updated_at: now
      ]
    ]

    case Repo.update_all(query, updates) do
      {0, _} -> {:error, :not_found}
      {1, _} -> :ok
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Changes the status of an order.

  Optimized operation to update only the `status` field
  of an order without needing to load the entire struct.

  ## Parameters

  - `order_id` - UUID of the order
  - `status` - New status ("PENDING", "CONFIRMED", "FAILED")

  ## Return

  - `:ok` - Status updated successfully
  - `{:error, :not_found}` - The order does not exist
  - `{:error, :invalid_status}` - The provided status is not valid

  ## Valid statuses

  - `"PENDING"` - Order pending processing
  - `"CONFIRMED"` - Order confirmed successfully
  - `"FAILED"` - Order failed

  ## Example

      iex> OrderRepository.set_status("550e8400-e29b-41d4-a716-446655440000", "CONFIRMED")
      :ok

      iex> OrderRepository.set_status("uuid", "INVALID")
      {:error, :invalid_status}
  """
  @impl true
  @spec set_status(String.t(), String.t()) :: :ok | {:error, term()}
  def set_status(order_id, status) when status in @valid_statuses do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(order_id)

    query =
      from o in "orders",
        where: o.id == ^uuid_binary

    updates = [
      set: [
        status: status,
        updated_at: now
      ]
    ]

    case Repo.update_all(query, updates) do
      {0, _} -> {:error, :not_found}
      {1, _} -> :ok
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  def set_status(_order_id, _status) do
    {:error, :invalid_status}
  end

  # ============================================================================
  # Private conversion functions
  # ============================================================================

  @doc false
  @spec to_domain(map()) :: Order.t()
  defp to_domain(row) do
    # Convert binary UUIDs to strings
    id = case row.id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end

    product_id = case row.product_id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end

    user_id = case row.user_id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end

    %Order{
      id: id,
      product_id: product_id,
      user_id: user_id,
      quantity: row.quantity,
      status: string_to_status(row.status),
      created_at: row.created_at,
      updated_at: row.updated_at
    }
  end

  @doc false
  @spec status_to_string(atom()) :: String.t()
  defp status_to_string(:pending), do: "PENDING"
  defp status_to_string(:confirmed), do: "CONFIRMED"
  defp status_to_string(:failed), do: "FAILED"
  defp status_to_string(nil), do: "PENDING"

  @doc false
  @spec string_to_status(String.t()) :: atom()
  defp string_to_status("PENDING"), do: :pending
  defp string_to_status("CONFIRMED"), do: :confirmed
  defp string_to_status("FAILED"), do: :failed
  defp string_to_status(_), do: :pending
end

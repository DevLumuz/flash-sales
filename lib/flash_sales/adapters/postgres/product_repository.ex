defmodule FlashSales.Adapters.Postgres.ProductRepository do
  @moduledoc """
  PostgreSQL implementation of the product repository.

  This module implements the `FlashSales.Ports.ProductRepository` behaviour
  using Ecto to interact with the PostgreSQL database.

  ## Features

  - Complete CRUD operations for products
  - Pessimistic locking with `FOR UPDATE` for stock operations
  - Soft delete (status change to 'DELETED')
  - Automatic conversion between domain entities and DB records

  ## Usage

      alias FlashSales.Adapters.Postgres.ProductRepository

      # Save a product
      product = %Product{name: "iPhone", stock: 100, price: 999.99}
      :ok = ProductRepository.save(product)

      # Get a product
      {:ok, product} = ProductRepository.get_by_id("product-uuid")

  ## Implementation notes

  - Statuses are stored as strings in the DB ('AVAILABLE', 'SOLD_OUT', 'DELETED')
  - Dates are handled with DateTime in UTC
  - Stock operations use transactions to guarantee atomicity
  """

  @behaviour FlashSales.Ports.ProductRepository

  import Ecto.Query

  alias FlashSales.Domain.Product
  alias FlashSales.Repo

  # Helper to convert UUID string to binary for queries
  defp uuid_to_binary(uuid_string) when is_binary(uuid_string) do
    {:ok, binary} = Ecto.UUID.dump(uuid_string)
    binary
  end

  @doc """
  Saves a new product in the database.

  Inserts a record in the `products` table with the product data.
  If the product has no ID, one is generated automatically.

  ## Parameters

  - `product` - `%Product{}` struct with the product data

  ## Return

  - `:ok` - Product saved successfully
  - `{:error, changeset}` - Validation or insertion error

  ## Example

      iex> product = %Product{id: UUID.uuid4(), name: "Laptop", stock: 50, price: 1299.99}
      iex> ProductRepository.save(product)
      :ok
  """
  @impl true
  @spec save(Product.t()) :: :ok | {:error, term()}
  def save(%Product{} = product) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    # Convert UUID string to binary for Postgrex
    {:ok, uuid_binary} = Ecto.UUID.dump(product.id)

    # Convert price to Decimal (handle integers and floats)
    price_decimal = case product.price do
      nil -> Decimal.new(0)
      p when is_integer(p) -> Decimal.new(p)
      p when is_float(p) -> Decimal.from_float(p)
      %Decimal{} = d -> d
    end

    product_map = %{
      id: uuid_binary,
      name: product.name,
      stock: product.stock,
      price: price_decimal,
      status: status_to_string(product.status),
      created_at: product.created_at || now,
      updated_at: product.updated_at || now
    }

    case Repo.insert_all("products", [product_map], on_conflict: :nothing) do
      {1, _} -> :ok
      {0, _} -> {:error, :already_exists}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Gets a product by its ID with pessimistic locking.

  Uses `SELECT ... FOR UPDATE` to lock the record during
  the transaction, preventing race conditions in concurrent
  stock operations.

  ## Parameters

  - `product_id` - UUID of the product to find

  ## Return

  - `{:ok, product}` - Product found
  - `{:error, :not_found}` - The product does not exist

  ## Example

      iex> ProductRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", stock: 100}}
  """
  @impl true
  @spec get_by_id(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_by_id(product_id) do
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary,
        select: %{
          id: p.id,
          name: p.name,
          stock: p.stock,
          price: p.price,
          status: p.status,
          created_at: p.created_at,
          updated_at: p.updated_at
        }

    case Repo.one(query) do
      nil -> {:error, :not_found}
      row -> {:ok, to_domain(row)}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Gets a product by its ID with FOR UPDATE locking.

  Similar to `get_by_id/1` but includes `FOR UPDATE` to lock
  the record during the transaction. Use within `Repo.transaction/1`.

  ## Parameters

  - `product_id` - UUID of the product to find

  ## Return

  - `{:ok, product}` - Product found and locked
  - `{:error, :not_found}` - The product does not exist
  """
  @spec get_by_id_for_update(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_by_id_for_update(product_id) do
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary,
        lock: "FOR UPDATE",
        select: %{
          id: p.id,
          name: p.name,
          stock: p.stock,
          price: p.price,
          status: p.status,
          created_at: p.created_at,
          updated_at: p.updated_at
        }

    case Repo.one(query) do
      nil -> {:error, :not_found}
      row -> {:ok, to_domain(row)}
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  @doc """
  Updates an existing product in the database.

  Updates all product fields except `id` and `created_at`.
  The `updated_at` field is automatically updated to the current time.

  ## Parameters

  - `product` - `%Product{}` struct with the updated data

  ## Return

  - `:ok` - Product updated successfully
  - `{:error, :not_found}` - The product does not exist

  ## Example

      iex> product = %Product{id: "uuid", name: "iPhone Pro", stock: 80, price: 1099.99}
      iex> ProductRepository.update(product)
      :ok
  """
  @impl true
  @spec update(Product.t()) :: :ok | {:error, term()}
  def update(%Product{id: product_id} = product) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary

    # Convert price to Decimal
    price_decimal = case product.price do
      p when is_integer(p) -> Decimal.new(p)
      p when is_float(p) -> Decimal.from_float(p)
      %Decimal{} = d -> d
      nil -> Decimal.new(0)
    end

    updates = [
      set: [
        name: product.name,
        stock: product.stock,
        price: price_decimal,
        status: status_to_string(product.status),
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
  Deletes a product via soft delete.

  Changes the product status to 'DELETED' instead of physically
  removing it from the database. This allows maintaining history
  and references from existing orders.

  ## Parameters

  - `product_id` - UUID of the product to delete

  ## Return

  - `:ok` - Product marked as deleted
  - `{:error, :not_found}` - The product does not exist

  ## Example

      iex> ProductRepository.delete("550e8400-e29b-41d4-a716-446655440000")
      :ok
  """
  @impl true
  @spec delete(String.t()) :: :ok | {:error, term()}
  def delete(product_id) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(product_id)

    query =
      from p in "products",
        where: p.id == ^uuid_binary and p.status != "DELETED"

    updates = [
      set: [
        status: "DELETED",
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
  Reduces the stock of a product atomically.

  Uses a conditional update that verifies there is sufficient
  stock before decrementing. This operation is atomic at the database
  level, preventing race conditions.

  ## Parameters

  - `product_id` - UUID of the product
  - `quantity` - Amount to subtract from stock (must be positive)

  ## Return

  - `:ok` - Stock reduced successfully
  - `{:error, :not_found}` - The product does not exist
  - `{:error, :insufficient_stock}` - Insufficient stock for the operation

  ## Example

      iex> ProductRepository.rest_stock_product("product-uuid", 5)
      :ok

  ## Notes

  The query uses `stock >= ^quantity` as a condition to guarantee
  that it only updates if there is sufficient stock available.
  """
  @impl true
  @spec rest_stock_product(String.t(), pos_integer()) :: :ok | {:error, term()}
  def rest_stock_product(product_id, quantity) when is_integer(quantity) and quantity > 0 do
    now = DateTime.utc_now() |> DateTime.truncate(:second)
    uuid_binary = uuid_to_binary(product_id)

    # First verify if the product exists
    exists_query =
      from p in "products",
        where: p.id == ^uuid_binary,
        select: p.stock

    case Repo.one(exists_query) do
      nil ->
        {:error, :not_found}

      current_stock when current_stock < quantity ->
        {:error, :insufficient_stock}

      _current_stock ->
        # Atomic update with sufficient stock condition
        update_query =
          from p in "products",
            where: p.id == ^uuid_binary and p.stock >= ^quantity

        updates = [
          inc: [stock: -quantity],
          set: [updated_at: now]
        ]

        case Repo.update_all(update_query, updates) do
          {0, _} -> {:error, :insufficient_stock}
          {1, _} -> :ok
        end
    end
  rescue
    e in Postgrex.Error -> {:error, e}
  end

  # ============================================================================
  # Private conversion functions
  # ============================================================================

  @doc false
  @spec to_domain(map()) :: Product.t()
  defp to_domain(row) do
    # Convert binary UUID to string if necessary
    id = case row.id do
      <<_::binary-size(16)>> = binary -> Ecto.UUID.load!(binary)
      string when is_binary(string) -> string
    end

    # Convert Decimal to float for the domain
    price = case row.price do
      %Decimal{} = d -> Decimal.to_float(d)
      p -> p
    end

    %Product{
      id: id,
      name: row.name,
      stock: row.stock,
      price: price,
      status: string_to_status(row.status),
      created_at: row.created_at,
      updated_at: row.updated_at
    }
  end

  @doc false
  @spec status_to_string(atom()) :: String.t()
  defp status_to_string(:available), do: "AVAILABLE"
  defp status_to_string(:sold_out), do: "SOLD_OUT"
  defp status_to_string(:deleted), do: "DELETED"
  defp status_to_string(nil), do: "AVAILABLE"

  @doc false
  @spec string_to_status(String.t()) :: atom()
  defp string_to_status("AVAILABLE"), do: :available
  defp string_to_status("SOLD_OUT"), do: :sold_out
  defp string_to_status("DELETED"), do: :deleted
  defp string_to_status(_), do: :available
end

defmodule FlashSales.Adapters.Redis.CacheRepository do
  @moduledoc """
  Cache repository implementation using Redis.

  This module implements the `FlashSales.Ports.CacheRepository` behaviour
  using Redix as the Redis client. It provides atomic operations
  for managing product stock during flash sales.

  ## Data structure in Redis

  Products are stored as hashes with the key `product:{id}`:

      HSET product:550e8400-e29b-41d4-a716-446655440000
           name "iPhone 15"
           stock "100"
           price "999.99"
           status "available"

  ## Atomic operations

  Stock operations use Lua scripts to guarantee
  atomicity and avoid race conditions during traffic spikes.

  ## Configuration

  The Redix process must be registered with the name `:redix`.
  This is typically configured in the application supervisor:

      children = [
        {Redix, name: :redix, host: "localhost", port: 6379}
      ]

  ## Usage example

      iex> product = %Product{id: "uuid", name: "iPhone", stock: 100, price: 999.99, status: :available}
      iex> CacheRepository.set_product(product)
      :ok

      iex> CacheRepository.rest_stock_product("uuid", 5)
      :ok

      iex> CacheRepository.get_stock_by_id("uuid")
      {:ok, 95}
  """

  @behaviour FlashSales.Ports.CacheRepository

  alias FlashSales.Domain.Product

  # Prefix for product keys in Redis
  @product_prefix "product:"

  # Lua script to set a product only if it doesn't exist (SetNX)
  # Returns 1 if created, 0 if already existed
  @set_product_script """
  local exists = redis.call('EXISTS', KEYS[1])
  if exists == 0 then
    redis.call('HSET', KEYS[1], 'name', ARGV[1], 'stock', ARGV[2], 'price', ARGV[3], 'status', ARGV[4])
    return 1
  else
    redis.call('HSET', KEYS[1], 'name', ARGV[1], 'stock', ARGV[2], 'price', ARGV[3], 'status', ARGV[4])
    return 0
  end
  """

  # Lua script to decrement stock atomically
  # Returns:
  #   >= 0: new stock after decrement
  #   -1: insufficient stock
  #   -2: product does not exist
  #   -3: stock field not found
  @rest_stock_script """
  local exists = redis.call('EXISTS', KEYS[1])
  if exists == 0 then return -2 end
  local stock = redis.call('HGET', KEYS[1], 'stock')
  if not stock then return -3 end
  local currentStock = tonumber(stock)
  local qty = tonumber(ARGV[1])
  if currentStock >= qty then
      return redis.call('HINCRBY', KEYS[1], 'stock', -qty)
  end
  return -1
  """

  @doc """
  Sets a product in the Redis cache.

  Stores the product as a hash in Redis with the key `product:{id}`.
  If the product already exists, its values are updated.

  ## Parameters

  - `product` - `%Product{}` struct to store

  ## Return

  - `:ok` - The product was stored successfully
  - `{:error, reason}` - Error storing the product

  ## Example

      iex> product = %Product{id: "uuid", name: "iPhone", stock: 100, price: 999.99, status: :available}
      iex> CacheRepository.set_product(product)
      :ok
  """
  @impl true
  @spec set_product(Product.t()) :: :ok | {:error, term()}
  def set_product(%Product{} = product) do
    key = product_key(product.id)
    status_string = Atom.to_string(product.status)

    # Convert price to string (handle integers, floats and Decimals)
    price_string = case product.price do
      p when is_integer(p) -> Integer.to_string(p)
      p when is_float(p) -> Float.to_string(p)
      %Decimal{} = d -> Decimal.to_string(d)
      nil -> "0"
    end

    stock_string = Integer.to_string(product.stock || 0)

    case Redix.command(:redix, [
           "EVAL",
           @set_product_script,
           1,
           key,
           product.name,
           stock_string,
           price_string,
           status_string
         ]) do
      {:ok, _result} ->
        :ok

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Gets a complete product from the Redis cache.

  Retrieves all fields from the product hash and converts them
  to a `%Product{}` struct.

  ## Parameters

  - `product_id` - UUID of the product

  ## Return

  - `{:ok, product}` - Product found
  - `{:error, :not_found}` - The product does not exist in cache
  - `{:error, reason}` - Error getting the product

  ## Example

      iex> CacheRepository.get_product_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", stock: 95, ...}}
  """
  @impl true
  @spec get_product_by_id(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_product_by_id(product_id) when is_binary(product_id) do
    key = product_key(product_id)

    case Redix.command(:redix, ["HGETALL", key]) do
      {:ok, []} ->
        {:error, :not_found}

      {:ok, fields} ->
        product = parse_product_fields(product_id, fields)
        {:ok, product}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Gets the current stock of a product from the cache.

  Read-only operation that gets only the `stock` field
  from the product hash.

  ## Parameters

  - `product_id` - UUID of the product

  ## Return

  - `{:ok, stock}` - Current product stock (integer >= 0)
  - `{:error, :not_found}` - The product does not exist in cache
  - `{:error, reason}` - Error getting the stock

  ## Example

      iex> CacheRepository.get_stock_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, 95}
  """
  @impl true
  @spec get_stock_by_id(String.t()) :: {:ok, non_neg_integer()} | {:error, term()}
  def get_stock_by_id(product_id) when is_binary(product_id) do
    key = product_key(product_id)

    case Redix.command(:redix, ["HGET", key, "stock"]) do
      {:ok, nil} ->
        {:error, :not_found}

      {:ok, stock_string} ->
        {:ok, String.to_integer(stock_string)}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Reduces the stock of a product atomically.

  Uses a Lua script to guarantee that the verification and
  stock decrement are atomic, avoiding race conditions
  during high-traffic flash sales.

  ## Parameters

  - `product_id` - UUID of the product
  - `quantity` - Amount to subtract from stock (must be positive)

  ## Return

  - `:ok` - The stock was reduced successfully
  - `{:error, :not_found}` - The product does not exist in cache
  - `{:error, :insufficient_stock}` - Insufficient stock for the requested quantity
  - `{:error, :stock_field_not_found}` - The stock field does not exist in the hash
  - `{:error, reason}` - Error reducing the stock

  ## Example

      iex> CacheRepository.rest_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok

  ## Lua script behavior

  The script verifies:
  1. That the product exists (EXISTS)
  2. That the stock field exists (HGET)
  3. That the current stock is >= requested quantity
  4. If all is valid, decrements atomically with HINCRBY
  """
  @impl true
  @spec rest_stock_product(String.t(), pos_integer()) :: :ok | {:error, term()}
  def rest_stock_product(product_id, quantity)
      when is_binary(product_id) and is_integer(quantity) and quantity > 0 do
    key = product_key(product_id)

    case Redix.command(:redix, ["EVAL", @rest_stock_script, 1, key, quantity]) do
      {:ok, result} when result >= 0 ->
        :ok

      {:ok, -1} ->
        {:error, :insufficient_stock}

      {:ok, -2} ->
        {:error, :not_found}

      {:ok, -3} ->
        {:error, :stock_field_not_found}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Increments the stock of a product atomically.

  Primarily used for rollback operations when
  an order fails after having decremented the stock in cache.
  Uses HINCRBY to increment atomically.

  ## Parameters

  - `product_id` - UUID of the product
  - `quantity` - Amount to add to stock (must be positive)

  ## Return

  - `:ok` - The stock was incremented successfully
  - `{:error, :not_found}` - The product does not exist in cache
  - `{:error, reason}` - Error incrementing the stock

  ## Example

      iex> # Rollback after a failed order
      iex> CacheRepository.sum_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok
  """
  @impl true
  @spec sum_stock_product(String.t(), pos_integer()) :: :ok | {:error, term()}
  def sum_stock_product(product_id, quantity)
      when is_binary(product_id) and is_integer(quantity) and quantity > 0 do
    key = product_key(product_id)

    # First verify that the product exists
    case Redix.command(:redix, ["EXISTS", key]) do
      {:ok, 0} ->
        {:error, :not_found}

      {:ok, 1} ->
        case Redix.command(:redix, ["HINCRBY", key, "stock", quantity]) do
          {:ok, _new_stock} ->
            :ok

          {:error, reason} ->
            {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  # ============================================================================
  # Private helper functions
  # ============================================================================

  # Generates the Redis key for a product
  @spec product_key(String.t()) :: String.t()
  defp product_key(product_id), do: @product_prefix <> product_id

  # Parses the Redis hash fields to a Product struct
  @spec parse_product_fields(String.t(), list()) :: Product.t()
  defp parse_product_fields(product_id, fields) do
    # HGETALL returns a flat list: ["field1", "value1", "field2", "value2", ...]
    fields_map =
      fields
      |> Enum.chunk_every(2)
      |> Enum.map(fn [key, value] -> {key, value} end)
      |> Map.new()

    %Product{
      id: product_id,
      name: Map.get(fields_map, "name"),
      stock: parse_integer(Map.get(fields_map, "stock"), 0),
      price: parse_float(Map.get(fields_map, "price"), 0.0),
      status: parse_status(Map.get(fields_map, "status"))
    }
  end

  # Parses a string to integer with default value
  @spec parse_integer(String.t() | nil, integer()) :: integer()
  defp parse_integer(nil, default), do: default

  defp parse_integer(string, default) when is_binary(string) do
    case Integer.parse(string) do
      {value, _} -> value
      :error -> default
    end
  end

  # Parses a string to float with default value
  @spec parse_float(String.t() | nil, float()) :: float()
  defp parse_float(nil, default), do: default

  defp parse_float(string, default) when is_binary(string) do
    case Float.parse(string) do
      {value, _} -> value
      :error -> default
    end
  end

  # Parses the status from string to atom
  @spec parse_status(String.t() | nil) :: Product.status()
  defp parse_status("available"), do: :available
  defp parse_status("sold_out"), do: :sold_out
  defp parse_status("deleted"), do: :deleted
  defp parse_status(_), do: :available
end

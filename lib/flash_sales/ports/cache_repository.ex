defmodule FlashSales.Ports.CacheRepository do
  @moduledoc """
  Behaviour that defines the contract for the cache repository.

  This module establishes the necessary operations to manage
  the product cache in Redis. The cache is fundamental for the
  flash sales system performance, enabling atomic stock operations
  without accessing the database.

  ## Purpose

  - Store product catalog for fast access
  - Atomic stock operations using Lua scripts
  - Reduce PostgreSQL load during traffic spikes

  ## Required functions

  - `set_product/1` - Sets a product in cache
  - `get_product_by_id/1` - Gets a product from cache
  - `get_stock_by_id/1` - Gets only the stock of a product
  - `rest_stock_product/2` - Atomically decrements stock
  - `sum_stock_product/2` - Increments stock (rollback)

  ## Atomic operations

  Stock operations (`rest_stock_product` and `sum_stock_product`)
  must be implemented using Lua scripts in Redis to guarantee
  atomicity and avoid race conditions.

  ## Implementation example

      defmodule FlashSales.Adapters.RedisCacheRepository do
        @behaviour FlashSales.Ports.CacheRepository

        @impl true
        def set_product(product), do: # implementation with Redix
      end
  """

  alias FlashSales.Domain.Product

  @doc """
  Sets a product in the cache.

  Stores all product information including its current stock.
  Used to synchronize the cache with the database.

  ## Parameters

  - `product` - `%Product{}` struct to store in cache

  ## Return

  - `:ok` - The product was stored successfully
  - `{:error, reason}` - Error storing the product

  ## Example

      iex> product = %Product{id: uuid, name: "iPhone", stock: 100, ...}
      iex> CacheRepository.set_product(product)
      :ok
  """
  @callback set_product(product :: Product.t()) :: :ok | {:error, term()}

  @doc """
  Atomically decrements a product's stock.

  This is the critical operation of the flash sales system. It must
  be implemented using Lua scripts to guarantee that:

  1. Read and write are atomic
  2. Negative stock is not allowed
  3. Returns error if stock is insufficient

  ## Parameters

  - `product_id` - Product UUID
  - `quantity` - Amount to subtract from stock (must be positive)

  ## Return

  - `:ok` - Stock was successfully decremented
  - `{:error, :not_found}` - Product doesn't exist in cache
  - `{:error, :insufficient_stock}` - Insufficient stock
  - `{:error, reason}` - Error decrementing stock

  ## Example

      iex> CacheRepository.rest_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok

  ## Suggested Lua script

      local stock = redis.call('HGET', KEYS[1], 'stock')
      if not stock then return -1 end
      if tonumber(stock) < tonumber(ARGV[1]) then return 0 end
      redis.call('HINCRBY', KEYS[1], 'stock', -tonumber(ARGV[1]))
      return 1
  """
  @callback rest_stock_product(product_id :: String.t(), quantity :: pos_integer()) ::
              :ok | {:error, term()}

  @doc """
  Gets the current stock of a product from cache.

  Read-only operation to query available stock
  without loading all product information.

  ## Parameters

  - `product_id` - Product UUID

  ## Return

  - `{:ok, stock}` - Current product stock (integer >= 0)
  - `{:error, :not_found}` - Product doesn't exist in cache
  - `{:error, reason}` - Error getting stock

  ## Example

      iex> CacheRepository.get_stock_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, 95}
  """
  @callback get_stock_by_id(product_id :: String.t()) :: {:ok, non_neg_integer()} | {:error, term()}

  @doc """
  Gets a complete product from cache.

  Retrieves all product information stored in cache,
  including name, price, stock and status.

  ## Parameters

  - `product_id` - Product UUID

  ## Return

  - `{:ok, product}` - Product found in cache
  - `{:error, :not_found}` - Product doesn't exist in cache
  - `{:error, reason}` - Error getting product

  ## Example

      iex> CacheRepository.get_product_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", stock: 95, ...}}
  """
  @callback get_product_by_id(product_id :: String.t()) :: {:ok, Product.t()} | {:error, term()}

  @doc """
  Atomically increments a product's stock.

  Used primarily for rollback operations when
  an order fails after having decremented stock in cache.

  ## Parameters

  - `product_id` - Product UUID
  - `quantity` - Amount to add to stock (must be positive)

  ## Return

  - `:ok` - Stock was successfully incremented
  - `{:error, :not_found}` - Product doesn't exist in cache
  - `{:error, reason}` - Error incrementing stock

  ## Example

      iex> # Rollback after a failed order
      iex> CacheRepository.sum_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok
  """
  @callback sum_stock_product(product_id :: String.t(), quantity :: pos_integer()) ::
              :ok | {:error, term()}
end

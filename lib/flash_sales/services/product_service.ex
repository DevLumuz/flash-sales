defmodule FlashSales.Services.ProductService do
  @moduledoc """
  Business service for product management.

  This module orchestrates product operations using a cache-first strategy:
  it first attempts to get data from the Redis cache, and if it fails,
  queries the PostgreSQL database and updates the cache.

  ## Responsibilities

  - Validate input data for products
  - Generate UUIDs for new products
  - Coordinate operations between cache and database
  - Keep the cache synchronized with the source of truth (PostgreSQL)

  ## Architecture

  Follows the hexagonal architecture pattern, where this service acts as
  the business core that uses ports (behaviours) to communicate
  with infrastructure adapters.

  ## Usage example

      # Save a new product
      attrs = %{name: "iPhone 15", stock: 100, price: 999.99}
      {:ok, product} = ProductService.save(attrs)

      # Get a product by ID (cache-first)
      {:ok, product} = ProductService.get_by_id("550e8400-e29b-41d4-a716-446655440000")
  """

  alias FlashSales.Domain.Product
  alias FlashSales.Adapters.Postgres.ProductRepository
  alias FlashSales.Adapters.Redis.CacheRepository

  require Logger

  @doc """
  Saves a new product in the system.

  This function performs the following operations:
  1. Validates the input data
  2. Generates a UUID v4 for the product
  3. Creates the product structure with timestamps
  4. Saves the product in PostgreSQL (source of truth)
  5. Stores the product in Redis cache

  ## Parameters

  - `attrs` - Map with the product attributes:
    - `:name` (required) - Product name
    - `:stock` (required) - Initial inventory quantity (>= 0)
    - `:price` (required) - Product price (> 0)
    - `:status` (optional) - Initial status, defaults to `:available`

  ## Return

  - `{:ok, product}` - Product created successfully
  - `{:error, :invalid_name}` - Empty or invalid name
  - `{:error, :invalid_stock}` - Negative stock
  - `{:error, :invalid_price}` - Non-positive price
  - `{:error, reason}` - Database or cache error

  ## Example

      iex> attrs = %{name: "MacBook Pro", stock: 50, price: 2499.99}
      iex> ProductService.save(attrs)
      {:ok, %Product{id: "...", name: "MacBook Pro", stock: 50, price: 2499.99, status: :available}}

      iex> ProductService.save(%{name: "", stock: 10, price: 100.0})
      {:error, :invalid_name}
  """
  @spec save(map()) :: {:ok, Product.t()} | {:error, term()}
  def save(attrs) when is_map(attrs) do
    # Body validation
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

      # Save in database (source of truth)
      case ProductRepository.save(product) do
        :ok ->
          # Save in cache for fast access
          case CacheRepository.set_product(product) do
            :ok ->
              Logger.info("Product created successfully: #{product.id}")
              {:ok, product}

            {:error, cache_error} ->
              # The product is in DB, but cache failed
              # We log the error but return success
              Logger.warning(
                "Product #{product.id} saved in DB but cache failed: #{inspect(cache_error)}"
              )

              {:ok, product}
          end

        {:error, reason} = error ->
          Logger.error("Error saving product: #{inspect(reason)}")
          error
      end
    end
  end

  @doc """
  Gets a product by its ID using a cache-first strategy.

  This function implements the cache-aside pattern:
  1. First attempts to get the product from Redis cache
  2. If there's a cache miss, queries PostgreSQL
  3. If the product is found in DB, updates the cache
  4. Returns the found product

  ## Parameters

  - `product_id` - UUID of the product to find

  ## Return

  - `{:ok, product}` - Product found
  - `{:error, :product_not_found}` - The product does not exist
  - `{:error, reason}` - Database or cache error

  ## Example

      iex> ProductService.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-...", name: "iPhone", ...}}

      iex> ProductService.get_by_id("non-existent-id")
      {:error, :product_not_found}

  ## Performance notes

  - Cache hit: ~1ms (Redis)
  - Cache miss: ~5-10ms (PostgreSQL + cache update)
  """
  @spec get_by_id(String.t()) :: {:ok, Product.t()} | {:error, term()}
  def get_by_id(product_id) when is_binary(product_id) do
    # Try to get from cache first
    case CacheRepository.get_product_by_id(product_id) do
      {:ok, product} ->
        Logger.debug("Cache hit for product: #{product_id}")
        {:ok, product}

      {:error, :not_found} ->
        # Cache miss - query database
        Logger.debug("Cache miss for product: #{product_id}, querying DB")
        fetch_from_db_and_cache(product_id)

      {:error, :product_not_found_in_cache} ->
        # Cache miss - query database
        Logger.debug("Cache miss for product: #{product_id}, querying DB")
        fetch_from_db_and_cache(product_id)

      {:error, reason} ->
        # Cache error - try DB as fallback
        Logger.warning("Cache error for product #{product_id}: #{inspect(reason)}, using DB")
        fetch_from_db_and_cache(product_id)
    end
  end

  # ============================================================================
  # Private validation functions
  # ============================================================================

  @spec validate_name(map()) :: :ok | {:error, :invalid_name} |  {:error, :name_required}
  defp validate_name(%{name: name}) when is_binary(name) and byte_size(name) > 0, do: :ok
  defp validate_name(%{name: _}), do: {:error, :invalid_naem}
  defp validate_name(_), do: {:error, :name_required}

  @spec validate_stock(map()) :: :ok | {:error, :invalid_stock}
  defp validate_stock(%{stock: stock}) when is_integer(stock) and stock >= 0, do: :ok
  defp validate_stock(%{stock: _}), do: {:error, :invalid_stock}
  defp validate_stock(_), do: {:error, :stock_required}

  @spec validate_price(map()) :: :ok | {:error, :invalid_price}
  defp validate_price(%{price:  price}) when is_number(price) and price > 0, do: :ok
  defp validate_price(%{price: _}), do: {:error, :invalid_price}
  defp validate_price(_),  do: {:error, :price_required}

  # ============================================================================
  # Private cache functions
  # ============================================================================

  @spec fetch_from_db_and_cache(String.t()) :: {:ok, Product.t()} | {:error, term()}
  defp fetch_from_db_and_cache(product_id) do
    case ProductRepository.get_by_id(product_id) do
      {:ok, product} ->
        # Update cache for future queries
        case CacheRepository.set_product(product) do
          :ok ->
            Logger.debug("Product #{product_id} loaded into cache from DB")

          {:error, cache_error} ->
            Logger.warning(
              "Could not update cache for product #{product_id}: #{inspect(cache_error)}"
            )
        end

        {:ok, product}

      {:error, :not_found} ->
        {:error, :product_not_found}

      {:error, reason} = error ->
        Logger.error("Error getting product #{product_id} from DB: #{inspect(reason)}")
        error
    end
  end
end

defmodule FlashSales.Services.OrderService do
  @moduledoc """
  Business service for purchase order management.

  This module implements the critical order creation flow in a flash sales
  system with high concurrency. It uses Redis for atomic stock operations
  and a message queue for asynchronous processing.

  ## Order creation flow

  1. Validates that the quantity is greater than 0
  2. Atomically decrements stock in Redis (prevents overselling)
  3. If there's a cache miss, loads product from DB and updates cache
  4. Creates the order in PostgreSQL with PENDING status
  5. Enqueues the job in Redis for asynchronous processing
  6. If any step fails after the decrement, rolls back the stock

  ## Consistency guarantees

  - **Atomicity in Redis**: Stock decrement uses Lua scripts
  - **Automatic rollback**: If order creation or enqueuing fails,
    the stock is restored in cache
  - **Eventual processing**: Workers confirm the order in DB

  ## Usage example

      attrs = %{
        product_id: "550e8400-e29b-41d4-a716-446655440000",
        user_id: "660e8400-e29b-41d4-a716-446655440001",
        quantity: 2
      }
      {:ok, order} = OrderService.create(attrs)
  """

  alias FlashSales.Domain.{Order, QueueOrder}
  alias FlashSales.Adapters.Postgres.{ProductRepository, OrderRepository}
  alias FlashSales.Adapters.Redis.{CacheRepository, QueueRepository}

  require Logger

  @doc """
  Creates a new purchase order.

  This function implements the complete order creation flow with
  atomic stock handling and enqueuing for asynchronous processing.

  ## Parameters

  - `attrs` - Map with the order attributes:
    - `:product_id` (required) - UUID of the product to purchase
    - `:user_id` (required) - UUID of the user making the purchase
    - `:quantity` (required) - Quantity to purchase (must be > 0)

  ## Return

  - `{:ok, order}` - Order created successfully (PENDING status)
  - `{:error, :invalid_quantity}` - Quantity <= 0
  - `{:error, :invalid_product_id}` - Empty or invalid product_id
  - `{:error, :invalid_user_id}` - Empty or invalid user_id
  - `{:error, :insufficient_stock}` - Insufficient stock for the quantity
  - `{:error, :product_not_found}` - The product does not exist
  - `{:error, reason}` - Database, cache, or queue error

  ## Example

      iex> attrs = %{product_id: "prod-uuid", user_id: "user-uuid", quantity: 2}
      iex> OrderService.create(attrs)
      {:ok, %Order{id: "...", status: :pending, quantity: 2}}

      iex> OrderService.create(%{product_id: "prod-uuid", user_id: "user-uuid", quantity: 0})
      {:error, :invalid_quantity}

  ## Implementation notes

  The stock is decremented in Redis BEFORE creating the order in DB.
  This prevents overselling but requires rollback if subsequent steps fail.
  """
  @spec create(map()) :: {:ok, Order.t()} | {:error, term()}
  def create(attrs) when is_map(attrs) do
    with :ok <- validate_quantity(attrs),
         :ok <- validate_product_id(attrs),
         :ok <- validate_user_id(attrs) do
      product_id = Map.get(attrs, :product_id)
      user_id = Map.get(attrs, :user_id)
      quantity = Map.get(attrs, :quantity)

      # Step 1: Atomically decrement stock in cache
      case decrement_stock_in_cache(product_id, quantity) do
        :ok ->
          # Step 2: Create order and enqueue job
          create_order_and_enqueue(product_id, user_id, quantity)

        {:error, :not_found} ->
          # Cache miss - load from DB and retry
          handle_cache_miss(product_id, user_id, quantity)

        {:error, :product_not_found_in_cache} ->
          # Cache miss - load from DB and retry
          handle_cache_miss(product_id, user_id, quantity)

        {:error, reason} = error ->
          Logger.error("Error decrementing stock in cache: #{inspect(reason)}")
          error
      end
    end
  end

  # ============================================================================
  # Private validation functions
  # ============================================================================

  @spec validate_quantity(map()) :: :ok | {:error, :invalid_quantity}
  defp validate_quantity(%{quantity: quantity}) when is_integer(quantity) and quantity > 0 do
    :ok
  end

  defp validate_quantity(_), do: {:error, :invalid_quantity}

  @spec validate_product_id(map()) :: :ok | {:error, :invalid_product_id}
  defp validate_product_id(%{product_id: product_id})
       when is_binary(product_id) and byte_size(product_id) > 0 do
    :ok
  end

  defp validate_product_id(_), do: {:error, :invalid_product_id}

  @spec validate_user_id(map()) :: :ok | {:error, :invalid_user_id}
  defp validate_user_id(%{user_id: user_id})
       when is_binary(user_id) and byte_size(user_id) > 0 do
    :ok
  end

  defp validate_user_id(_), do: {:error, :invalid_user_id}

  # ============================================================================
  # Private stock functions
  # ============================================================================

  @spec decrement_stock_in_cache(String.t(), pos_integer()) :: :ok | {:error, term()}
  defp decrement_stock_in_cache(product_id, quantity) do
    CacheRepository.rest_stock_product(product_id, quantity)
  end

  @spec rollback_stock_in_cache(String.t(), pos_integer()) :: :ok | {:error, term()}
  defp rollback_stock_in_cache(product_id, quantity) do
    case CacheRepository.sum_stock_product(product_id, quantity) do
      :ok ->
        Logger.info("Stock rollback successful for product #{product_id}: +#{quantity}")
        :ok

      {:error, reason} ->
        Logger.error(
          "Error in stock rollback for product #{product_id}: #{inspect(reason)}"
        )

        {:error, reason}
    end
  end

  # ============================================================================
  # Private cache miss functions
  # ============================================================================

  @spec handle_cache_miss(String.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp handle_cache_miss(product_id, user_id, quantity) do
    Logger.debug("Cache miss for product #{product_id}, loading from DB")

    # Load product from DB
    case ProductRepository.get_by_id(product_id) do
      {:ok, product} ->
        # Save in cache
        case CacheRepository.set_product(product) do
          :ok ->
            Logger.debug("Product #{product_id} loaded into cache from DB")
            # Retry stock decrement
            retry_with_cached_product(product_id, user_id, quantity)

          {:error, cache_error} ->
            Logger.error("Error saving product to cache: #{inspect(cache_error)}")
            {:error, cache_error}
        end

      {:error, :not_found} ->
        {:error, :product_not_found}

      {:error, reason} = error ->
        Logger.error("Error getting product from DB: #{inspect(reason)}")
        error
    end
  end

  @spec retry_with_cached_product(String.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp retry_with_cached_product(product_id, user_id, quantity) do
    case decrement_stock_in_cache(product_id, quantity) do
      :ok ->
        create_order_and_enqueue(product_id, user_id, quantity)

      {:error, reason} = error ->
        Logger.error("Error decrementing stock after cache refresh: #{inspect(reason)}")
        error
    end
  end

  # ============================================================================
  # Private order creation functions
  # ============================================================================

  @spec create_order_and_enqueue(String.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp create_order_and_enqueue(product_id, user_id, quantity) do
    now = DateTime.utc_now()

    order = %Order{
      id: UUID.uuid4(),
      product_id: product_id,
      user_id: user_id,
      quantity: quantity,
      status: :pending,
      created_at: now,
      updated_at: now
    }

    # Step 2: Create order in DB with PENDING status
    case OrderRepository.create(order) do
      :ok ->
        # Step 3: Enqueue job for asynchronous processing
        enqueue_order_job(order, product_id, quantity)

      {:error, reason} = error ->
        # Rollback stock in cache
        Logger.error("Error creating order in DB: #{inspect(reason)}, performing rollback")
        rollback_stock_in_cache(product_id, quantity)
        error
    end
  end

  @spec enqueue_order_job(Order.t(), String.t(), pos_integer()) ::
          {:ok, Order.t()} | {:error, term()}
  defp enqueue_order_job(order, product_id, quantity) do
    queue_order = QueueOrder.from_order(order)

    case QueueRepository.send(queue_order) do
      :ok ->
        Logger.info("Order #{order.id} created and enqueued successfully")
        {:ok, order}

      {:error, reason} = error ->
        # Rollback stock in cache
        # Note: The order is already in DB with PENDING status
        # The recovery worker can handle this
        Logger.error("Error enqueuing order #{order.id}: #{inspect(reason)}, performing rollback")
        rollback_stock_in_cache(product_id, quantity)

        # Mark order as FAILED since it couldn't be enqueued
        case OrderRepository.set_status(order.id, "FAILED") do
          :ok ->
            Logger.info("Order #{order.id} marked as FAILED")

          {:error, status_error} ->
            Logger.error("Error marking order as FAILED: #{inspect(status_error)}")
        end

        error
    end
  end
end

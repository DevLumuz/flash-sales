defmodule FlashSales.Domain.Errors do
  @moduledoc """
  Module that defines domain errors for the flash sales system.

  This module centralizes all business errors that can occur
  during system operations. Errors are represented as
  atoms to facilitate pattern matching.

  ## Error Types

  ### Product errors
  - `:product_not_found` - The product does not exist in the database
  - `:product_exists` - The product already exists (when trying to create a duplicate)
  - `:insufficient_stock` - There is not enough stock for the operation

  ### Cache errors
  - `:product_not_found_in_cache` - The product is not in Redis
  - `:stock_field_not_found` - The stock field does not exist in cache

  ## Usage

      case result do
        {:error, :product_not_found} ->
          # Handle product not found
        {:error, :insufficient_stock} ->
          # Handle insufficient stock
        {:ok, product} ->
          # Successful operation
      end
  """

  @typedoc """
  Product-related errors.
  """
  @type product_error ::
          :product_not_found
          | :product_not_exists
          | :product_exists
          | :insufficient_stock

  @typedoc """
  Redis cache-related errors.
  """
  @type cache_error ::
          :product_not_found_in_cache
          | :stock_field_not_found

  @typedoc """
  Order-related errors.
  """
  @type order_error ::
          :order_not_found
          | :order_already_processed
          | :invalid_order_status

  @typedoc """
  User-related errors.
  """
  @type user_error ::
          :user_not_found
          | :user_inactive
          | :user_banned
          | :invalid_credentials

  @typedoc """
  All possible domain errors.
  """
  @type t ::
          product_error()
          | cache_error()
          | order_error()
          | user_error()

  # ============================================================================
  # Product Errors
  # ============================================================================

  @doc """
  Error when the product is not found in the database.
  """
  @spec product_not_found() :: {:error, :product_not_found}
  def product_not_found, do: {:error, :product_not_found}

  @doc """
  Error when the product does not exist (alias of product_not_found).
  """
  @spec product_not_exists() :: {:error, :product_not_exists}
  def product_not_exists, do: {:error, :product_not_exists}

  @doc """
  Error when there is not enough stock for the requested operation.
  """
  @spec insufficient_stock() :: {:error, :insufficient_stock}
  def insufficient_stock, do: {:error, :insufficient_stock}

  @doc """
  Error when trying to create a product that already exists.
  """
  @spec product_exists() :: {:error, :product_exists}
  def product_exists, do: {:error, :product_exists}

  # ============================================================================
  # Cache Errors
  # ============================================================================

  @doc """
  Error when the product is not found in the Redis cache.
  """
  @spec product_not_found_in_cache() :: {:error, :product_not_found_in_cache}
  def product_not_found_in_cache, do: {:error, :product_not_found_in_cache}

  @doc """
  Error when the stock field does not exist in the cache.
  """
  @spec stock_field_not_found() :: {:error, :stock_field_not_found}
  def stock_field_not_found, do: {:error, :stock_field_not_found}

  # ============================================================================
  # Order Errors
  # ============================================================================

  @doc """
  Error when the order is not found.
  """
  @spec order_not_found() :: {:error, :order_not_found}
  def order_not_found, do: {:error, :order_not_found}

  @doc """
  Error when the order has already been processed.
  """
  @spec order_already_processed() :: {:error, :order_already_processed}
  def order_already_processed, do: {:error, :order_already_processed}

  @doc """
  Error when the order status is invalid for the operation.
  """
  @spec invalid_order_status() :: {:error, :invalid_order_status}
  def invalid_order_status, do: {:error, :invalid_order_status}

  # ============================================================================
  # User Errors
  # ============================================================================

  @doc """
  Error when the user is not found.
  """
  @spec user_not_found() :: {:error, :user_not_found}
  def user_not_found, do: {:error, :user_not_found}

  @doc """
  Error when the user is inactive.
  """
  @spec user_inactive() :: {:error, :user_inactive}
  def user_inactive, do: {:error, :user_inactive}

  @doc """
  Error when the user is banned.
  """
  @spec user_banned() :: {:error, :user_banned}
  def user_banned, do: {:error, :user_banned}

  @doc """
  Error when the credentials are invalid.
  """
  @spec invalid_credentials() :: {:error, :invalid_credentials}
  def invalid_credentials, do: {:error, :invalid_credentials}

  # ============================================================================
  # Utility Functions
  # ============================================================================

  @doc """
  Converts a domain error to a human-readable message.

  ## Parameters

  - `error` - Atom representing the error

  ## Example

      iex> FlashSales.Domain.Errors.to_message(:product_not_found)
      "Product not found"
  """
  @spec to_message(t()) :: String.t()
  def to_message(:product_not_found), do: "Product not found"
  def to_message(:product_not_exists), do: "Product does not exist"
  def to_message(:insufficient_stock), do: "Insufficient stock"
  def to_message(:product_exists), do: "Product already exists"
  def to_message(:product_not_found_in_cache), do: "Product not found in cache"
  def to_message(:stock_field_not_found), do: "Stock field not found"
  def to_message(:order_not_found), do: "Order not found"
  def to_message(:order_already_processed), do: "Order has already been processed"
  def to_message(:invalid_order_status), do: "Invalid order status"
  def to_message(:user_not_found), do: "User not found"
  def to_message(:user_inactive), do: "User inactive"
  def to_message(:user_banned), do: "User blocked"
  def to_message(:invalid_credentials), do: "Invalid credentials"
  def to_message(error), do: "Unknown error: #{inspect(error)}"

  @doc """
  Checks if an error is retryable.

  Cache errors are generally retryable, while
  business errors are not.

  ## Example

      iex> FlashSales.Domain.Errors.retryable?(:product_not_found_in_cache)
      true

      iex> FlashSales.Domain.Errors.retryable?(:insufficient_stock)
      false
  """
  @spec retryable?(t()) :: boolean()
  def retryable?(:product_not_found_in_cache), do: true
  def retryable?(:stock_field_not_found), do: true
  def retryable?(_error), do: false
end

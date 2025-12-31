defmodule FlashSales.Ports.ProductRepository do
  @moduledoc """
  Behaviour that defines the contract for the product repository.

  This module establishes the necessary CRUD operations to manage
  products in the flash sales system. Concrete implementations
  can use PostgreSQL, memory, or any other storage.

  ## Required functions

  - `save/1` - Saves a new product
  - `get_by_id/1` - Gets a product by its ID
  - `update/1` - Updates an existing product
  - `delete/1` - Deletes a product (soft delete by changing status to DELETED)
  - `rest_stock_product/2` - Decrements a product's stock

  ## Implementation example

      defmodule FlashSales.Adapters.PostgresProductRepository do
        @behaviour FlashSales.Ports.ProductRepository

        @impl true
        def save(product), do: # implementation
      end
  """

  alias FlashSales.Domain.Product

  @doc """
  Saves a new product in the repository.

  ## Parameters

  - `product` - `%Product{}` struct with the product data to save

  ## Return

  - `:ok` - Product was saved successfully
  - `{:error, reason}` - Error saving the product

  ## Example

      iex> product = %Product{id: uuid, name: "iPhone", price: 999.99, stock: 100}
      iex> ProductRepository.save(product)
      :ok
  """
  @callback save(product :: Product.t()) :: :ok | {:error, term()}

  @doc """
  Gets a product by its unique identifier.

  ## Parameters

  - `product_id` - UUID of the product to find

  ## Return

  - `{:ok, product}` - Product found
  - `{:error, :not_found}` - Product doesn't exist
  - `{:error, reason}` - Error finding the product

  ## Example

      iex> ProductRepository.get_by_id("550e8400-e29b-41d4-a716-446655440000")
      {:ok, %Product{id: "550e8400-e29b-41d4-a716-446655440000", name: "iPhone", ...}}
  """
  @callback get_by_id(product_id :: String.t()) :: {:ok, Product.t()} | {:error, term()}

  @doc """
  Updates an existing product in the repository.

  The product must exist previously. All fields are updated
  except ID and created_at.

  ## Parameters

  - `product` - `%Product{}` struct with the updated data

  ## Return

  - `:ok` - Product was updated successfully
  - `{:error, :not_found}` - Product doesn't exist
  - `{:error, reason}` - Error updating the product

  ## Example

      iex> product = %Product{id: uuid, name: "iPhone Pro", price: 1099.99, stock: 50}
      iex> ProductRepository.update(product)
      :ok
  """
  @callback update(product :: Product.t()) :: :ok | {:error, term()}

  @doc """
  Deletes a product from the repository.

  Performs a soft delete by changing the product status to 'DELETED'.
  The product remains in the database but won't be available
  for sale operations.

  ## Parameters

  - `product_id` - UUID of the product to delete

  ## Return

  - `:ok` - Product was deleted successfully
  - `{:error, :not_found}` - Product doesn't exist
  - `{:error, reason}` - Error deleting the product

  ## Example

      iex> ProductRepository.delete("550e8400-e29b-41d4-a716-446655440000")
      :ok
  """
  @callback delete(product_id :: String.t()) :: :ok | {:error, term()}

  @doc """
  Decrements a product's stock.

  This operation must be atomic to avoid race conditions
  in high concurrency scenarios. Uses SELECT FOR UPDATE or
  similar mechanisms to guarantee consistency.

  ## Parameters

  - `product_id` - Product UUID
  - `quantity` - Amount to subtract from stock (must be positive)

  ## Return

  - `:ok` - Stock was successfully decremented
  - `{:error, :not_found}` - Product doesn't exist
  - `{:error, :insufficient_stock}` - Insufficient stock for the operation
  - `{:error, reason}` - Error decrementing stock

  ## Example

      iex> ProductRepository.rest_stock_product("550e8400-e29b-41d4-a716-446655440000", 5)
      :ok
  """
  @callback rest_stock_product(product_id :: String.t(), quantity :: pos_integer()) ::
              :ok | {:error, term()}
end

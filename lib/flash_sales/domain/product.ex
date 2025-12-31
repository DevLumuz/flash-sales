defmodule FlashSales.Domain.Product do
  @moduledoc """
  Domain entity representing a product in the flash sales system.

  A product has limited stock and can be in different states:
  - `:available` - Available for purchase
  - `:sold_out` - Sold out (stock = 0)
  - `:deleted` - Deleted from the system

  ## Example

      iex> product = %FlashSales.Domain.Product{
      ...>   id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   name: "iPhone 15",
      ...>   stock: 100,
      ...>   price: 999.99,
      ...>   status: :available
      ...> }
  """

  @typedoc """
  Possible product statuses.
  """
  @type status :: :available | :sold_out | :deleted

  @typedoc """
  Structure representing a product.

  ## Fields

  - `id` - Unique UUID identifier of the product
  - `name` - Product name
  - `stock` - Available quantity in inventory
  - `price` - Product price
  - `status` - Current product status
  - `created_at` - Creation date and time
  - `updated_at` - Last update date and time
  """
  @type t :: %__MODULE__{
          id: String.t() | nil,
          name: String.t(),
          stock: non_neg_integer(),
          price: float(),
          status: status(),
          created_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  @derive {Jason.Encoder, only: [:id, :name, :stock, :price, :status, :created_at, :updated_at]}
  defstruct [
    :id,
    :name,
    :stock,
    :price,
    :status,
    :created_at,
    :updated_at
  ]

  @doc """
  Creates a new product with the provided values.

  ## Parameters

  - `attrs` - Map with the product attributes

  ## Example

      iex> FlashSales.Domain.Product.new(%{name: "Laptop", stock: 50, price: 1299.99})
      %FlashSales.Domain.Product{
        id: nil,
        name: "Laptop",
        stock: 50,
        price: 1299.99,
        status: :available,
        created_at: nil,
        updated_at: nil
      }
  """
  @spec new(map()) :: t()
  def new(attrs) when is_map(attrs) do
    %__MODULE__{
      id: Map.get(attrs, :id),
      name: Map.get(attrs, :name),
      stock: Map.get(attrs, :stock, 0),
      price: Map.get(attrs, :price, 0.0),
      status: Map.get(attrs, :status, :available),
      created_at: Map.get(attrs, :created_at),
      updated_at: Map.get(attrs, :updated_at)
    }
  end

  @doc """
  Checks if the product is available for purchase.

  ## Example

      iex> product = %FlashSales.Domain.Product{status: :available, stock: 10}
      iex> FlashSales.Domain.Product.available?(product)
      true
  """
  @spec available?(t()) :: boolean()
  def available?(%__MODULE__{status: :available, stock: stock}) when stock > 0, do: true
  def available?(_product), do: false

  @doc """
  Checks if there is enough stock for the requested quantity.

  ## Parameters

  - `product` - The product to check
  - `quantity` - Requested quantity

  ## Example

      iex> product = %FlashSales.Domain.Product{stock: 10}
      iex> FlashSales.Domain.Product.has_stock?(product, 5)
      true
  """
  @spec has_stock?(t(), non_neg_integer()) :: boolean()
  def has_stock?(%__MODULE__{stock: stock}, quantity) when stock >= quantity, do: true
  def has_stock?(_product, _quantity), do: false
end

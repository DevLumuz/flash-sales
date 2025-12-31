defmodule FlashSales.Domain.Product do
  @moduledoc """
  Entidad de dominio que representa un producto en el sistema de ventas flash.

  Un producto tiene stock limitado y puede estar en diferentes estados:
  - `:available` - Disponible para compra
  - `:sold_out` - Agotado (stock = 0)
  - `:deleted` - Eliminado del sistema

  ## Ejemplo

      iex> product = %FlashSales.Domain.Product{
      ...>   id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   name: "iPhone 15",
      ...>   stock: 100,
      ...>   price: 999.99,
      ...>   status: :available
      ...> }
  """

  @typedoc """
  Estados posibles de un producto.
  """
  @type status :: :available | :sold_out | :deleted

  @typedoc """
  Estructura que representa un producto.

  ## Campos

  - `id` - Identificador único UUID del producto
  - `name` - Nombre del producto
  - `stock` - Cantidad disponible en inventario
  - `price` - Precio del producto
  - `status` - Estado actual del producto
  - `created_at` - Fecha y hora de creación
  - `updated_at` - Fecha y hora de última actualización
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
  Crea un nuevo producto con los valores proporcionados.

  ## Parámetros

  - `attrs` - Mapa con los atributos del producto

  ## Ejemplo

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
  Verifica si el producto está disponible para compra.

  ## Ejemplo

      iex> product = %FlashSales.Domain.Product{status: :available, stock: 10}
      iex> FlashSales.Domain.Product.available?(product)
      true
  """
  @spec available?(t()) :: boolean()
  def available?(%__MODULE__{status: :available, stock: stock}) when stock > 0, do: true
  def available?(_product), do: false

  @doc """
  Verifica si hay suficiente stock para la cantidad solicitada.

  ## Parámetros

  - `product` - El producto a verificar
  - `quantity` - Cantidad solicitada

  ## Ejemplo

      iex> product = %FlashSales.Domain.Product{stock: 10}
      iex> FlashSales.Domain.Product.has_stock?(product, 5)
      true
  """
  @spec has_stock?(t(), non_neg_integer()) :: boolean()
  def has_stock?(%__MODULE__{stock: stock}, quantity) when stock >= quantity, do: true
  def has_stock?(_product, _quantity), do: false
end

defmodule FlashSales.Domain.Order do
  @moduledoc """
  Entidad de dominio que representa una orden de compra en el sistema de ventas flash.

  Una orden pasa por diferentes estados durante su ciclo de vida:
  - `:pending` - Orden creada, esperando procesamiento
  - `:confirmed` - Orden confirmada exitosamente
  - `:failed` - Orden fallida (stock insuficiente, error de procesamiento, etc.)

  ## Flujo de una orden

  1. Se crea con estado `:pending` cuando el usuario solicita la compra
  2. Se encola para procesamiento asíncrono
  3. El worker procesa la orden y la marca como `:confirmed` o `:failed`

  ## Ejemplo

      iex> order = %FlashSales.Domain.Order{
      ...>   id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   quantity: 2,
      ...>   status: :pending
      ...> }
  """

  @typedoc """
  Estados posibles de una orden.
  """
  @type status :: :pending | :confirmed | :failed

  @typedoc """
  Estructura que representa una orden de compra.

  ## Campos

  - `id` - Identificador único UUID de la orden
  - `product_id` - UUID del producto asociado
  - `user_id` - UUID del usuario que realizó la orden
  - `quantity` - Cantidad de productos solicitados
  - `status` - Estado actual de la orden
  - `created_at` - Fecha y hora de creación
  - `updated_at` - Fecha y hora de última actualización
  """
  @type t :: %__MODULE__{
          id: String.t() | nil,
          product_id: String.t(),
          user_id: String.t(),
          quantity: pos_integer(),
          status: status(),
          created_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  @derive {Jason.Encoder, only: [:id, :product_id, :user_id, :quantity, :status, :created_at, :updated_at]}
  defstruct [
    :id,
    :product_id,
    :user_id,
    :quantity,
    :status,
    :created_at,
    :updated_at
  ]

  @doc """
  Crea una nueva orden con los valores proporcionados.

  Por defecto, la orden se crea con estado `:pending`.

  ## Parámetros

  - `attrs` - Mapa con los atributos de la orden

  ## Ejemplo

      iex> FlashSales.Domain.Order.new(%{
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   quantity: 2
      ...> })
      %FlashSales.Domain.Order{
        id: nil,
        product_id: "660e8400-e29b-41d4-a716-446655440001",
        user_id: "770e8400-e29b-41d4-a716-446655440002",
        quantity: 2,
        status: :pending,
        created_at: nil,
        updated_at: nil
      }
  """
  @spec new(map()) :: t()
  def new(attrs) when is_map(attrs) do
    %__MODULE__{
      id: Map.get(attrs, :id),
      product_id: Map.get(attrs, :product_id),
      user_id: Map.get(attrs, :user_id),
      quantity: Map.get(attrs, :quantity, 1),
      status: Map.get(attrs, :status, :pending),
      created_at: Map.get(attrs, :created_at),
      updated_at: Map.get(attrs, :updated_at)
    }
  end

  @doc """
  Verifica si la orden está pendiente de procesamiento.

  ## Ejemplo

      iex> order = %FlashSales.Domain.Order{status: :pending}
      iex> FlashSales.Domain.Order.pending?(order)
      true
  """
  @spec pending?(t()) :: boolean()
  def pending?(%__MODULE__{status: :pending}), do: true
  def pending?(_order), do: false

  @doc """
  Verifica si la orden fue confirmada exitosamente.

  ## Ejemplo

      iex> order = %FlashSales.Domain.Order{status: :confirmed}
      iex> FlashSales.Domain.Order.confirmed?(order)
      true
  """
  @spec confirmed?(t()) :: boolean()
  def confirmed?(%__MODULE__{status: :confirmed}), do: true
  def confirmed?(_order), do: false

  @doc """
  Verifica si la orden falló.

  ## Ejemplo

      iex> order = %FlashSales.Domain.Order{status: :failed}
      iex> FlashSales.Domain.Order.failed?(order)
      true
  """
  @spec failed?(t()) :: boolean()
  def failed?(%__MODULE__{status: :failed}), do: true
  def failed?(_order), do: false
end

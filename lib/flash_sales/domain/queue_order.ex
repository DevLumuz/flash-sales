defmodule FlashSales.Domain.QueueOrder do
  @moduledoc """
  Estructura que representa un job de orden en la cola de procesamiento.

  Este módulo define el payload que se envía a la cola de Redis para
  el procesamiento asíncrono de órdenes. Los workers consumen estos
  jobs para confirmar o rechazar las órdenes.

  ## Flujo del job

  1. Se crea cuando una orden es aceptada inicialmente
  2. Se serializa a JSON y se encola en Redis
  3. Un worker lo consume y procesa
  4. Se actualiza el estado de la orden según el resultado

  ## Ejemplo

      iex> queue_order = %FlashSales.Domain.QueueOrder{
      ...>   order_id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   quantity: 2,
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   created_at: ~U[2024-01-15 10:30:00Z]
      ...> }
  """

  @typedoc """
  Estructura que representa un job de orden para la cola.

  ## Campos

  - `order_id` - UUID de la orden a procesar
  - `product_id` - UUID del producto de la orden
  - `quantity` - Cantidad de productos solicitados
  - `user_id` - UUID del usuario que realizó la orden
  - `created_at` - Fecha y hora de creación del job
  """
  @type t :: %__MODULE__{
          order_id: String.t(),
          product_id: String.t(),
          quantity: pos_integer(),
          user_id: String.t(),
          created_at: DateTime.t() | nil
        }

  @derive {Jason.Encoder, only: [:order_id, :product_id, :quantity, :user_id, :created_at]}
  defstruct [
    :order_id,
    :product_id,
    :quantity,
    :user_id,
    :created_at
  ]

  @doc """
  Crea un nuevo job de cola a partir de los atributos proporcionados.

  ## Parámetros

  - `attrs` - Mapa con los atributos del job

  ## Ejemplo

      iex> FlashSales.Domain.QueueOrder.new(%{
      ...>   order_id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   quantity: 2,
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002"
      ...> })
  """
  @spec new(map()) :: t()
  def new(attrs) when is_map(attrs) do
    %__MODULE__{
      order_id: Map.get(attrs, :order_id),
      product_id: Map.get(attrs, :product_id),
      quantity: Map.get(attrs, :quantity),
      user_id: Map.get(attrs, :user_id),
      created_at: Map.get(attrs, :created_at, DateTime.utc_now())
    }
  end

  @doc """
  Crea un job de cola a partir de una orden existente.

  ## Parámetros

  - `order` - Una estructura `FlashSales.Domain.Order`

  ## Ejemplo

      iex> order = %FlashSales.Domain.Order{
      ...>   id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   quantity: 2
      ...> }
      iex> FlashSales.Domain.QueueOrder.from_order(order)
  """
  @spec from_order(FlashSales.Domain.Order.t()) :: t()
  def from_order(%FlashSales.Domain.Order{} = order) do
    %__MODULE__{
      order_id: order.id,
      product_id: order.product_id,
      quantity: order.quantity,
      user_id: order.user_id,
      created_at: DateTime.utc_now()
    }
  end

  @doc """
  Serializa el job a JSON para enviarlo a la cola.

  ## Ejemplo

      iex> queue_order = %FlashSales.Domain.QueueOrder{
      ...>   order_id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   quantity: 2,
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002"
      ...> }
      iex> FlashSales.Domain.QueueOrder.to_json(queue_order)
      {:ok, "{\\"order_id\\":\\"550e8400-e29b-41d4-a716-446655440000\\",...}"}
  """
  @spec to_json(t()) :: {:ok, String.t()} | {:error, term()}
  def to_json(%__MODULE__{} = queue_order) do
    Jason.encode(queue_order)
  end

  @doc """
  Deserializa un job desde JSON.

  ## Parámetros

  - `json` - String JSON con los datos del job

  ## Ejemplo

      iex> json = "{\\"order_id\\":\\"550e8400\\",\\"product_id\\":\\"660e8400\\",\\"quantity\\":2,\\"user_id\\":\\"770e8400\\"}"
      iex> FlashSales.Domain.QueueOrder.from_json(json)
      {:ok, %FlashSales.Domain.QueueOrder{...}}
  """
  @spec from_json(String.t()) :: {:ok, t()} | {:error, term()}
  def from_json(json) when is_binary(json) do
    case Jason.decode(json) do
      {:ok, data} ->
        queue_order = %__MODULE__{
          order_id: Map.get(data, "order_id"),
          product_id: Map.get(data, "product_id"),
          quantity: Map.get(data, "quantity"),
          user_id: Map.get(data, "user_id"),
          created_at: parse_datetime(Map.get(data, "created_at"))
        }

        {:ok, queue_order}

      {:error, reason} ->
        {:error, reason}
    end
  end

  # Función auxiliar para parsear datetime desde string
  defp parse_datetime(nil), do: nil

  defp parse_datetime(datetime_string) when is_binary(datetime_string) do
    case DateTime.from_iso8601(datetime_string) do
      {:ok, datetime, _offset} -> datetime
      {:error, _} -> nil
    end
  end

  defp parse_datetime(%DateTime{} = datetime), do: datetime
end

defmodule FlashSales.Domain.QueueOrder do
  @moduledoc """
  Structure representing an order job in the processing queue.

  This module defines the payload that is sent to the Redis queue for
  asynchronous order processing. Workers consume these
  jobs to confirm or reject orders.

  ## Job Flow

  1. Created when an order is initially accepted
  2. Serialized to JSON and queued in Redis
  3. A worker consumes and processes it
  4. The order status is updated according to the result

  ## Example

      iex> queue_order = %FlashSales.Domain.QueueOrder{
      ...>   order_id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   quantity: 2,
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   created_at: ~U[2024-01-15 10:30:00Z]
      ...> }
  """

  @typedoc """
  Structure representing an order job for the queue.

  ## Fields

  - `order_id` - UUID of the order to process
  - `product_id` - UUID of the order's product
  - `quantity` - Quantity of products requested
  - `user_id` - UUID of the user who placed the order
  - `created_at` - Job creation date and time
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
  Creates a new queue job from the provided attributes.

  ## Parameters

  - `attrs` - Map with the job attributes

  ## Example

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
  Creates a queue job from an existing order.

  ## Parameters

  - `order` - A `FlashSales.Domain.Order` structure

  ## Example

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
  Serializes the job to JSON for sending to the queue.

  ## Example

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
  Deserializes a job from JSON.

  ## Parameters

  - `json` - JSON string with the job data

  ## Example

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

  # Helper function to parse datetime from string
  defp parse_datetime(nil), do: nil

  defp parse_datetime(datetime_string) when is_binary(datetime_string) do
    case DateTime.from_iso8601(datetime_string) do
      {:ok, datetime, _offset} -> datetime
      {:error, _} -> nil
    end
  end

  defp parse_datetime(%DateTime{} = datetime), do: datetime
end

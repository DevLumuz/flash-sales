defmodule FlashSales.Domain.Order do
  @moduledoc """
  Domain entity representing a purchase order in the flash sales system.

  An order goes through different states during its lifecycle:
  - `:pending` - Order created, awaiting processing
  - `:confirmed` - Order successfully confirmed
  - `:failed` - Order failed (insufficient stock, processing error, etc.)

  ## Order Flow

  1. Created with `:pending` status when the user requests a purchase
  2. Queued for asynchronous processing
  3. Worker processes the order and marks it as `:confirmed` or `:failed`

  ## Example

      iex> order = %FlashSales.Domain.Order{
      ...>   id: "550e8400-e29b-41d4-a716-446655440000",
      ...>   product_id: "660e8400-e29b-41d4-a716-446655440001",
      ...>   user_id: "770e8400-e29b-41d4-a716-446655440002",
      ...>   quantity: 2,
      ...>   status: :pending
      ...> }
  """

  @typedoc """
  Possible order statuses.
  """
  @type status :: :pending | :confirmed | :failed

  @typedoc """
  Structure representing a purchase order.

  ## Fields

  - `id` - Unique UUID identifier of the order
  - `product_id` - UUID of the associated product
  - `user_id` - UUID of the user who placed the order
  - `quantity` - Quantity of products requested
  - `status` - Current order status
  - `created_at` - Creation date and time
  - `updated_at` - Last update date and time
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
  Creates a new order with the provided values.

  By default, the order is created with `:pending` status.

  ## Parameters

  - `attrs` - Map with the order attributes

  ## Example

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
  Checks if the order is pending processing.

  ## Example

      iex> order = %FlashSales.Domain.Order{status: :pending}
      iex> FlashSales.Domain.Order.pending?(order)
      true
  """
  @spec pending?(t()) :: boolean()
  def pending?(%__MODULE__{status: :pending}), do: true
  def pending?(_order), do: false

  @doc """
  Checks if the order was successfully confirmed.

  ## Example

      iex> order = %FlashSales.Domain.Order{status: :confirmed}
      iex> FlashSales.Domain.Order.confirmed?(order)
      true
  """
  @spec confirmed?(t()) :: boolean()
  def confirmed?(%__MODULE__{status: :confirmed}), do: true
  def confirmed?(_order), do: false

  @doc """
  Checks if the order failed.

  ## Example

      iex> order = %FlashSales.Domain.Order{status: :failed}
      iex> FlashSales.Domain.Order.failed?(order)
      true
  """
  @spec failed?(t()) :: boolean()
  def failed?(%__MODULE__{status: :failed}), do: true
  def failed?(_order), do: false
end

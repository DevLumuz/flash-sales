# =============================================================================
# OrderController.ex - Controller for order endpoints
# =============================================================================
# Handles HTTP requests related to purchase orders.
# =============================================================================

defmodule FlashSalesWeb.OrderController do
  @moduledoc """
  Controller for order management.

  Exposes HTTP endpoints for creating purchase orders.
  Delegates business logic to the `OrderService` service.

  ## Endpoints

  - `POST /api/orders` - Create a new order
  """

  use FlashSalesWeb, :controller

  alias FlashSales.Services.OrderService

  @doc """
  Creates a new purchase order.

  ## Request

      POST /api/orders
      Content-Type: application/json

      {
        "product_id": "550e8400-e29b-41d4-a716-446655440000",
        "user_id": "660e8400-e29b-41d4-a716-446655440001",
        "quantity": 2
      }

  ## Response (201 Created)

      {
        "message": "order created",
        "order_details": {
          "order_id": "770e8400-e29b-41d4-a716-446655440002",
          "product_id": "550e8400-e29b-41d4-a716-446655440000",
          "user_id": "660e8400-e29b-41d4-a716-446655440001",
          "quantity": 2,
          "status": "pending",
          "created_at": "2024-01-15T10:30:00Z"
        }
      }

  ## Errors

  - 400 Bad Request - Invalid input data
  - 409 Conflict - Insufficient stock
  - 404 Not Found - Product not found
  - 500 Internal Server Error - Server error
  """
  def create(conn, params) do
    attrs = %{
      product_id: Map.get(params, "product_id"),
      user_id: Map.get(params, "user_id"),
      quantity: Map.get(params, "quantity")
    }

    case OrderService.create(attrs) do
      {:ok, order} ->
        conn
        |> put_status(:created)
        |> json(%{
          message: "order created",
          order_details: order_to_json(order)
        })

      {:error, :invalid_quantity} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "invalid quantity",
          message: "Quantity must be a number greater than 0"
        })

      {:error, :invalid_product_id} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "invalid product_id",
          message: "product_id is required and must be a valid UUID"
        })

      {:error, :invalid_user_id} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "invalid user_id",
          message: "user_id is required and must be a valid UUID"
        })

      {:error, :insufficient_stock} ->
        conn
        |> put_status(:conflict)
        |> json(%{
          error: "insufficient stock",
          message: "Insufficient stock for the requested quantity"
        })

      {:error, :product_not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          error: "product not found",
          message: "Product does not exist"
        })

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          error: inspect(reason),
          message: "Error creating the order"
        })
    end
  end

  # Converts an order to JSON format
  defp order_to_json(order) do
    %{
      order_id: order.id,
      product_id: order.product_id,
      user_id: order.user_id,
      quantity: order.quantity,
      status: Atom.to_string(order.status),
      created_at: order.created_at
    }
  end
end

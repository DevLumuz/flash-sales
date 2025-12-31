# =============================================================================
# OrderController.ex - Controller para endpoints de órdenes
# =============================================================================
# Maneja las peticiones HTTP relacionadas con órdenes de compra.
# =============================================================================

defmodule FlashSalesWeb.OrderController do
  @moduledoc """
  Controller para la gestión de órdenes.

  Expone los endpoints HTTP para crear órdenes de compra.
  Delega la lógica de negocio al servicio `OrderService`.

  ## Endpoints

  - `POST /api/orders` - Crear una nueva orden
  """

  use FlashSalesWeb, :controller

  alias FlashSales.Services.OrderService

  @doc """
  Crea una nueva orden de compra.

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

  ## Errores

  - 400 Bad Request - Datos de entrada inválidos
  - 409 Conflict - Stock insuficiente
  - 404 Not Found - Producto no encontrado
  - 500 Internal Server Error - Error del servidor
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
          message: "La cantidad debe ser un número mayor a 0"
        })

      {:error, :invalid_product_id} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "invalid product_id",
          message: "El product_id es requerido y debe ser un UUID válido"
        })

      {:error, :invalid_user_id} ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: "invalid user_id",
          message: "El user_id es requerido y debe ser un UUID válido"
        })

      {:error, :insufficient_stock} ->
        conn
        |> put_status(:conflict)
        |> json(%{
          error: "insufficient stock",
          message: "Stock insuficiente para la cantidad solicitada"
        })

      {:error, :product_not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{
          error: "product not found",
          message: "El producto no existe"
        })

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{
          error: inspect(reason),
          message: "Error creando la orden"
        })
    end
  end

  # Convierte una orden a formato JSON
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

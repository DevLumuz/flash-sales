# =============================================================================
# ProductController.ex - Controller for product endpoints
# =============================================================================
# Handles HTTP requests related to products:
# create, get, and query stock.
# =============================================================================

defmodule FlashSalesWeb.ProductController do
  @moduledoc """
  Controller for product management.

  Exposes HTTP endpoints for creating and querying products.
  Delegates business logic to the `ProductService` service.

  ## Endpoints

  - `POST /api/products` - Create a new product
  - `GET /api/products/:id` - Get a product by ID
  - `GET /api/products/:id/stock` - Get a product's stock
  """

  use FlashSalesWeb, :controller

  alias FlashSales.Services.ProductService

  @doc """
  Creates a new product.

  ## Request

      POST /api/products
      Content-Type: application/json

      {
        "name": "iPhone 15",
        "stock": 100,
        "price": 999.99
      }

  ## Response (201 Created)

      {
        "message": "product created",
        "product": {
          "id": "550e8400-e29b-41d4-a716-446655440000",
          "name": "iPhone 15",
          "stock": 100,
          "price": 999.99,
          "status": "available"
        }
      }

  ## Errors

  - 400 Bad Request - Invalid input data
  - 500 Internal Server Error - Server error
  """
  def create(conn, params) do
    attrs = %{
      name: Map.get(params, "name"),
      stock: Map.get(params, "stock"),
      price: Map.get(params, "price")
    }

    case ProductService.save(attrs) do
      {:ok, product} ->
        conn
        |> put_status(:created)
        |> json(%{
          message: "product created",
          product: product_to_json(product)
        })

      {:error, :invalid_name} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid name", message: "Product name is required"})

      {:error, :invalid_stock} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid stock", message: "Stock must be a number >= 0"})

      {:error, :invalid_price} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid price", message: "Price must be a number > 0"})

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: inspect(reason), message: "Error creating the product"})
    end
  end

  @doc """
  Gets a product by its ID.

  ## Request

      GET /api/products/:id

  ## Response (200 OK)

      {
        "product": {
          "id": "550e8400-e29b-41d4-a716-446655440000",
          "name": "iPhone 15",
          "stock": 100,
          "price": 999.99,
          "status": "available"
        }
      }

  ## Errors

  - 404 Not Found - Product not found
  - 500 Internal Server Error - Server error
  """
  def show(conn, %{"id" => product_id}) do
    case ProductService.get_by_id(product_id) do
      {:ok, product} ->
        conn
        |> put_status(:ok)
        |> json(%{product: product_to_json(product)})

      {:error, :product_not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not found", message: "Product not found"})

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: inspect(reason), message: "Error getting the product"})
    end
  end

  @doc """
  Gets a product's stock.

  ## Request

      GET /api/products/:id/stock

  ## Response (200 OK)

      {
        "product_id": "550e8400-e29b-41d4-a716-446655440000",
        "stock": 95,
        "message": "stock queried successfully"
      }

  ## Errors

  - 404 Not Found - Product not found
  - 500 Internal Server Error - Server error
  """
  def stock(conn, %{"id" => product_id}) do
    case ProductService.get_by_id(product_id) do
      {:ok, product} ->
        conn
        |> put_status(:ok)
        |> json(%{
          message: "stock queried successfully",
          product_id: product.id,
          stock: product.stock
        })

      {:error, :product_not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not found", message: "Product not found"})

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: inspect(reason), message: "Error querying stock"})
    end
  end

  # Converts a product to JSON format
  defp product_to_json(product) do
    %{
      id: product.id,
      name: product.name,
      stock: product.stock,
      price: product.price,
      status: Atom.to_string(product.status)
    }
  end
end

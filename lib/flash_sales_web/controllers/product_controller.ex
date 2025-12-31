# =============================================================================
# ProductController.ex - Controller para endpoints de productos
# =============================================================================
# Maneja las peticiones HTTP relacionadas con productos:
# crear, obtener y consultar stock.
# =============================================================================

defmodule FlashSalesWeb.ProductController do
  @moduledoc """
  Controller para la gestión de productos.

  Expone los endpoints HTTP para crear y consultar productos.
  Delega la lógica de negocio al servicio `ProductService`.

  ## Endpoints

  - `POST /api/products` - Crear un nuevo producto
  - `GET /api/products/:id` - Obtener un producto por ID
  - `GET /api/products/:id/stock` - Obtener el stock de un producto
  """

  use FlashSalesWeb, :controller

  alias FlashSales.Services.ProductService

  @doc """
  Crea un nuevo producto.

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

  ## Errores

  - 400 Bad Request - Datos de entrada inválidos
  - 500 Internal Server Error - Error del servidor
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
        |> json(%{error: "invalid name", message: "El nombre del producto es requerido"})

      {:error, :invalid_stock} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid stock", message: "El stock debe ser un número >= 0"})

      {:error, :invalid_price} ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "invalid price", message: "El precio debe ser un número > 0"})

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: inspect(reason), message: "Error creando el producto"})
    end
  end

  @doc """
  Obtiene un producto por su ID.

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

  ## Errores

  - 404 Not Found - Producto no encontrado
  - 500 Internal Server Error - Error del servidor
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
        |> json(%{error: "not found", message: "Producto no encontrado"})

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: inspect(reason), message: "Error obteniendo el producto"})
    end
  end

  @doc """
  Obtiene el stock de un producto.

  ## Request

      GET /api/products/:id/stock

  ## Response (200 OK)

      {
        "product_id": "550e8400-e29b-41d4-a716-446655440000",
        "stock": 95,
        "message": "stock consultado correctamente"
      }

  ## Errores

  - 404 Not Found - Producto no encontrado
  - 500 Internal Server Error - Error del servidor
  """
  def stock(conn, %{"id" => product_id}) do
    case ProductService.get_by_id(product_id) do
      {:ok, product} ->
        conn
        |> put_status(:ok)
        |> json(%{
          message: "stock consultado correctamente",
          product_id: product.id,
          stock: product.stock
        })

      {:error, :product_not_found} ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "not found", message: "Producto no encontrado"})

      {:error, reason} ->
        conn
        |> put_status(:internal_server_error)
        |> json(%{error: inspect(reason), message: "Error consultando el stock"})
    end
  end

  # Convierte un producto a formato JSON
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

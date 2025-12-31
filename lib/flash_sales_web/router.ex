# =============================================================================
# Router.ex - API route definitions
# =============================================================================
# This module defines all HTTP routes for the application and the processing
# pipelines that are applied to each route group.
# =============================================================================

defmodule FlashSalesWeb.Router do
  @moduledoc """
  Main router for the Flash Sales API.

  Defines HTTP routes and processing pipelines.
  All routes are for a JSON API (no HTML views).

  ## Available routes

  ### Products
  - `POST /api/products` - Create a new product
  - `GET /api/products/:id` - Get a product by ID
  - `GET /api/products/:id/stock` - Get a product's stock

  ### Orders
  - `POST /api/orders` - Create a new order

  ## Pipelines

  - `:api` - Pipeline for JSON API requests
    - Accepts only content-type application/json
    - Does not include CSRF protection (no sessions)
  """

  use FlashSalesWeb, :router

  # Pipeline for API requests
  # Configures plugs specific to a JSON API
  pipeline :api do
    plug :accepts, ["json"]
  end

  # API routes
  scope "/api", FlashSalesWeb do
    pipe_through :api

    # Product routes
    # POST /api/products - Create product
    post "/products", ProductController, :create

    # GET /api/products/:id - Get product
    get "/products/:id", ProductController, :show

    # GET /api/products/:id/stock - Get product stock
    get "/products/:id/stock", ProductController, :stock

    # Order routes
    # POST /api/orders - Create order
    post "/orders", OrderController, :create
  end

  # Health check route (useful for load balancers and Kubernetes)
  scope "/", FlashSalesWeb do
    pipe_through :api

    get "/health", HealthController, :check
  end
end

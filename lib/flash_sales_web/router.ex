# =============================================================================
# Router.ex - Definición de rutas de la API
# =============================================================================
# Este módulo define todas las rutas HTTP de la aplicación y los pipelines
# de procesamiento que se aplican a cada grupo de rutas.
# =============================================================================

defmodule FlashSalesWeb.Router do
  @moduledoc """
  Router principal de la API Flash Sales.

  Define las rutas HTTP y los pipelines de procesamiento.
  Todas las rutas son para una API JSON (sin vistas HTML).

  ## Rutas disponibles

  ### Productos
  - `POST /api/products` - Crear un nuevo producto
  - `GET /api/products/:id` - Obtener un producto por ID
  - `GET /api/products/:id/stock` - Obtener el stock de un producto

  ### Órdenes
  - `POST /api/orders` - Crear una nueva orden

  ## Pipelines

  - `:api` - Pipeline para requests de API JSON
    - Acepta solo content-type application/json
    - No incluye protección CSRF (no hay sesiones)
  """

  use FlashSalesWeb, :router

  # Pipeline para requests de API
  # Configura los plugs específicos para una API JSON
  pipeline :api do
    plug :accepts, ["json"]
  end

  # Rutas de la API
  scope "/api", FlashSalesWeb do
    pipe_through :api

    # Rutas de productos
    # POST /api/products - Crear producto
    post "/products", ProductController, :create

    # GET /api/products/:id - Obtener producto
    get "/products/:id", ProductController, :show

    # GET /api/products/:id/stock - Obtener stock del producto
    get "/products/:id/stock", ProductController, :stock

    # Rutas de órdenes
    # POST /api/orders - Crear orden
    post "/orders", OrderController, :create
  end

  # Ruta de health check (útil para load balancers y Kubernetes)
  scope "/", FlashSalesWeb do
    pipe_through :api

    get "/health", HealthController, :check
  end
end

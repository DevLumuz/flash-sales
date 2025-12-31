# =============================================================================
# FlashSalesWeb.ex - Módulo principal del contexto web
# =============================================================================
# Este módulo define las macros y funciones compartidas para todos los
# componentes web de la aplicación (controllers, views, router, etc.).
# =============================================================================

defmodule FlashSalesWeb do
  @moduledoc """
  Módulo principal del contexto web de Flash Sales.

  Proporciona macros para definir controllers, views y otros componentes web.
  Cada macro importa las funciones y módulos necesarios para ese tipo de componente.

  ## Uso

      defmodule FlashSalesWeb.ProductController do
        use FlashSalesWeb, :controller
        # Ahora tienes acceso a todas las funciones de controller
      end
  """

  @doc """
  Macro para definir un controller.

  Importa:
  - `Plug.Conn` para manipulación de conexiones
  - `Phoenix.Controller` para funciones de controller
  - Helpers de rutas y verificación de rutas
  """
  def controller do
    quote do
      use Phoenix.Controller,
        formats: [:json],
        layouts: []

      import Plug.Conn

      unquote(verified_routes())
    end
  end

  @doc """
  Macro para definir el router.

  Importa:
  - `Phoenix.Router` para definición de rutas
  - `Plug.Conn` para manipulación de conexiones
  - Helpers de verificación de rutas
  """
  def router do
    quote do
      use Phoenix.Router, helpers: false

      import Plug.Conn
      import Phoenix.Controller

      unquote(verified_routes())
    end
  end

  @doc """
  Macro para definir un channel (no usado en esta API, pero disponible).
  """
  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  @doc """
  Macro para verificación de rutas.

  Proporciona el helper `~p` para generar rutas verificadas en tiempo de compilación.
  """
  def verified_routes do
    quote do
      use Phoenix.VerifiedRoutes,
        endpoint: FlashSalesWeb.Endpoint,
        router: FlashSalesWeb.Router,
        statics: []
    end
  end

  @doc """
  Macro principal para usar los diferentes tipos de componentes.

  ## Ejemplo

      use FlashSalesWeb, :controller
      use FlashSalesWeb, :router
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end

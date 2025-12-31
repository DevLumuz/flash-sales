# =============================================================================
# FlashSalesWeb.ex - Main web context module
# =============================================================================
# This module defines the macros and shared functions for all web components
# of the application (controllers, views, router, etc.).
# =============================================================================

defmodule FlashSalesWeb do
  @moduledoc """
  Main web context module for Flash Sales.

  Provides macros for defining controllers, views, and other web components.
  Each macro imports the necessary functions and modules for that component type.

  ## Usage

      defmodule FlashSalesWeb.ProductController do
        use FlashSalesWeb, :controller
        # Now you have access to all controller functions
      end
  """

  @doc """
  Macro for defining a controller.

  Imports:
  - `Plug.Conn` for connection manipulation
  - `Phoenix.Controller` for controller functions
  - Route helpers and route verification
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
  Macro for defining the router.

  Imports:
  - `Phoenix.Router` for route definition
  - `Plug.Conn` for connection manipulation
  - Route verification helpers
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
  Macro for defining a channel (not used in this API, but available).
  """
  def channel do
    quote do
      use Phoenix.Channel
    end
  end

  @doc """
  Macro for route verification.

  Provides the `~p` helper for generating compile-time verified routes.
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
  Main macro for using different component types.

  ## Example

      use FlashSalesWeb, :controller
      use FlashSalesWeb, :router
  """
  defmacro __using__(which) when is_atom(which) do
    apply(__MODULE__, which, [])
  end
end

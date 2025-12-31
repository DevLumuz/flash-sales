# =============================================================================
# Endpoint.ex - HTTP entry point for the application
# =============================================================================
# The endpoint is the first point of contact for all HTTP requests.
# It configures the plugs that process each request before reaching the router.
# =============================================================================

defmodule FlashSalesWeb.Endpoint do
  @moduledoc """
  HTTP endpoint for the Flash Sales application.

  This module configures the HTTP request processing pipeline.
  Each request passes through a series of plugs before reaching the router.

  ## Processing pipeline

  1. **Plug.RequestId** - Generates a unique ID for each request
  2. **Plug.Telemetry** - Emits telemetry events for metrics
  3. **Plug.Parsers** - Parses the request body (JSON, form, etc.)
  4. **Plug.MethodOverride** - Allows HTTP method override
  5. **Plug.Head** - Converts HEAD requests to GET
  6. **Router** - Routes the request to the appropriate controller

  ## Configuration

  Configuration is defined in `config/config.exs` and `config/runtime.exs`:

      config :flash_sales, FlashSalesWeb.Endpoint,
        url: [host: "localhost"],
        http: [port: 4000],
        secret_key_base: "..."
  """

  use Phoenix.Endpoint, otp_app: :flash_sales

  # Plug to generate a unique ID per request
  # This ID is included in logs to facilitate debugging
  plug Plug.RequestId

  # Telemetry plug for metrics and observability
  # Emits events that can be captured by monitoring tools
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  # Request parser
  # Configures how different content types are parsed
  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  # Allows HTTP method override using _method in the body
  # Useful for clients that don't support PUT/PATCH/DELETE
  plug Plug.MethodOverride

  # Converts HEAD requests to GET (without body in the response)
  plug Plug.Head

  # Main application router
  # All requests that pass the previous plugs arrive here
  plug FlashSalesWeb.Router
end

# =============================================================================
# Endpoint.ex - Punto de entrada HTTP de la aplicación
# =============================================================================
# El endpoint es el primer punto de contacto para todas las peticiones HTTP.
# Configura los plugs que procesan cada request antes de llegar al router.
# =============================================================================

defmodule FlashSalesWeb.Endpoint do
  @moduledoc """
  Endpoint HTTP de la aplicación Flash Sales.

  Este módulo configura el pipeline de procesamiento de requests HTTP.
  Cada request pasa por una serie de plugs antes de llegar al router.

  ## Pipeline de procesamiento

  1. **Plug.RequestId** - Genera un ID único para cada request
  2. **Plug.Telemetry** - Emite eventos de telemetría para métricas
  3. **Plug.Parsers** - Parsea el body de la request (JSON, form, etc.)
  4. **Plug.MethodOverride** - Permite override de métodos HTTP
  5. **Plug.Head** - Convierte HEAD requests a GET
  6. **Router** - Enruta la request al controller apropiado

  ## Configuración

  La configuración se define en `config/config.exs` y `config/runtime.exs`:

      config :flash_sales, FlashSalesWeb.Endpoint,
        url: [host: "localhost"],
        http: [port: 4000],
        secret_key_base: "..."
  """

  use Phoenix.Endpoint, otp_app: :flash_sales

  # Plug para generar un ID único por request
  # Este ID se incluye en los logs para facilitar el debugging
  plug Plug.RequestId

  # Plug de telemetría para métricas y observabilidad
  # Emite eventos que pueden ser capturados por herramientas de monitoreo
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  # Parser de requests
  # Configura cómo se parsean los diferentes tipos de contenido
  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  # Permite override del método HTTP usando _method en el body
  # Útil para clientes que no soportan PUT/PATCH/DELETE
  plug Plug.MethodOverride

  # Convierte requests HEAD a GET (sin body en la respuesta)
  plug Plug.Head

  # Router principal de la aplicación
  # Todas las requests que pasan los plugs anteriores llegan aquí
  plug FlashSalesWeb.Router
end

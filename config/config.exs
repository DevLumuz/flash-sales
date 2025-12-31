# =============================================================================
# Config.exs - Configuración base del proyecto Flash Sales
# =============================================================================
# Este archivo contiene la configuración compartida entre todos los entornos
# (dev, test, prod). Las configuraciones específicas de cada entorno se
# importan al final del archivo.
# =============================================================================

import Config

# -----------------------------------------------------------------------------
# Configuración de la aplicación Flash Sales
# -----------------------------------------------------------------------------
# Namespace de Ecto y configuración general de la aplicación.
# -----------------------------------------------------------------------------
config :flash_sales,
  # Repositorio Ecto principal para acceso a PostgreSQL
  ecto_repos: [FlashSales.Repo],
  # Generadores de Phoenix: usamos UUIDs binarios como claves primarias
  generators: [binary_id: true]

# -----------------------------------------------------------------------------
# Configuración del Endpoint Phoenix
# -----------------------------------------------------------------------------
# El endpoint es el punto de entrada de todas las peticiones HTTP.
# Configura el servidor web, parsers y adaptadores.
# -----------------------------------------------------------------------------
config :flash_sales, FlashSalesWeb.Endpoint,
  # URL base para generación de enlaces
  url: [host: "localhost"],
  # Clave secreta para firmar cookies y tokens (se sobreescribe en runtime.exs)
  secret_key_base: "CAMBIAR_EN_PRODUCCION_CON_VARIABLE_DE_ENTORNO",
  # Configuración del renderizador de errores
  render_errors: [
    formats: [json: FlashSalesWeb.ErrorJSON],
    layout: false
  ],
  # Adaptador Plug para el servidor HTTP
  adapter: Bandit.PhoenixAdapter,
  # PubSub para comunicación entre procesos (útil para broadcasting)
  pubsub_server: FlashSales.PubSub,
  # Recarga en vivo deshabilitada por defecto (se habilita en dev.exs)
  live_view: [signing_salt: "flash_sales_salt"]

# -----------------------------------------------------------------------------
# Configuración de JSON
# -----------------------------------------------------------------------------
# Usamos Jason como librería JSON por su alto rendimiento.
# Phoenix lo usará automáticamente para serializar respuestas.
# -----------------------------------------------------------------------------
config :phoenix, :json_library, Jason

# -----------------------------------------------------------------------------
# Configuración del Logger
# -----------------------------------------------------------------------------
# Formato y nivel de logging. En producción se ajusta en runtime.exs.
# -----------------------------------------------------------------------------
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id, :user_id, :order_id]

# -----------------------------------------------------------------------------
# Configuración de Ecto
# -----------------------------------------------------------------------------
# Configuración global de Ecto que aplica a todos los repositorios.
# -----------------------------------------------------------------------------
config :flash_sales, FlashSales.Repo,
  # Usar UUIDs como tipo de migración por defecto
  migration_primary_key: [type: :binary_id],
  migration_foreign_key: [type: :binary_id]

# -----------------------------------------------------------------------------
# Importar configuración específica del entorno
# -----------------------------------------------------------------------------
# Cada entorno (dev, test, prod) tiene su propio archivo de configuración
# que sobreescribe o extiende estas configuraciones base.
# -----------------------------------------------------------------------------
import_config "#{config_env()}.exs"

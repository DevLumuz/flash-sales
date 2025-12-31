# =============================================================================
# Dev.exs - Configuración del entorno de desarrollo
# =============================================================================
# Configuraciones específicas para desarrollo local.
# Las variables de entorno se cargan desde el .env del directorio padre
# (compartido con la versión Go) en runtime.exs
# =============================================================================

import Config

# -----------------------------------------------------------------------------
# Configuración de PostgreSQL para desarrollo (valores por defecto)
# -----------------------------------------------------------------------------
# Estos valores se sobreescriben si existe DSN en el .env
# -----------------------------------------------------------------------------
config :flash_sales, FlashSales.Repo,
  username: "postgres",
  password: "12345",
  hostname: "localhost",
  database: "flash-sales_dev",
  show_sensitive_data_on_connection_error: true,
  pool_size: 10,
  port: 5432

# -----------------------------------------------------------------------------
# Configuración de Redis para desarrollo (valores por defecto)
# -----------------------------------------------------------------------------
# Estos valores se sobreescriben si existe REDIS_ADDRES en el .env
# -----------------------------------------------------------------------------
config :flash_sales, :redis,
  host: "localhost",
  port: 6379,
  database: 0,
  password: nil,
  name: :redix,
  pool_size: 5

# -----------------------------------------------------------------------------
# Configuración del Endpoint para desarrollo
# -----------------------------------------------------------------------------
# Habilita características útiles para desarrollo como recarga de código,
# debugging detallado y servidor HTTP local.
# -----------------------------------------------------------------------------
config :flash_sales, FlashSalesWeb.Endpoint,
  # Escuchar en todas las interfaces en el puerto 4000
  http: [ip: {127, 0, 0, 1}, port: 4000],
  # Habilitar verificación de origen (CORS)
  check_origin: false,
  # Habilitar recarga de código en caliente
  code_reloader: true,
  # Mostrar errores detallados en respuestas
  debug_errors: true,
  # Clave secreta para desarrollo (NO usar en producción)
  secret_key_base: "dev_secret_key_base_cambiar_en_produccion_12345678901234567890",
  # Configuración de watchers para recarga automática
  watchers: []

# -----------------------------------------------------------------------------
# Configuración de Live Reload
# -----------------------------------------------------------------------------
# Recarga automática del navegador cuando cambian archivos.
# Útil para desarrollo de APIs cuando se prueban con herramientas web.
# -----------------------------------------------------------------------------
config :flash_sales, FlashSalesWeb.Endpoint,
  live_reload: [
    patterns: [
      ~r"priv/gettext/.*(po)$",
      ~r"lib/flash_sales_web/(controllers|components)/.*(ex)$"
    ]
  ]

# -----------------------------------------------------------------------------
# Configuración del Logger para desarrollo
# -----------------------------------------------------------------------------
# Nivel de log en :debug para ver toda la información durante desarrollo.
# -----------------------------------------------------------------------------
config :logger, :console,
  level: :debug,
  format: "[$level] $message\n"

# -----------------------------------------------------------------------------
# Configuración de Phoenix para desarrollo
# -----------------------------------------------------------------------------
# Habilita el plug de debugging de Phoenix para inspeccionar requests.
# -----------------------------------------------------------------------------
config :phoenix, :plug_init_mode, :runtime

# -----------------------------------------------------------------------------
# Configuración de stacktraces
# -----------------------------------------------------------------------------
# Mostrar stacktraces completos en desarrollo para facilitar debugging.
# -----------------------------------------------------------------------------
config :phoenix, :stacktrace_depth, 20

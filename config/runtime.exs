# =============================================================================
# Runtime.exs - Configuración en tiempo de ejecución
# =============================================================================
# Este archivo se ejecuta al iniciar la aplicación (no en compilación).
# Lee variables de entorno para configurar la aplicación.
# Usa las mismas variables que la versión Go del proyecto.
# =============================================================================

import Config

# -----------------------------------------------------------------------------
# Cargar archivo .env del directorio padre (compartido con versión Go)
# -----------------------------------------------------------------------------
# Intentamos cargar el .env del directorio padre para compartir configuración
# -----------------------------------------------------------------------------
parent_env_path = Path.join([__DIR__, "..", "..", ".env"])

if File.exists?(parent_env_path) do
  parent_env_path
  |> File.read!()
  |> String.split("\n")
  |> Enum.each(fn line ->
    case String.split(line, "=", parts: 2) do
      [key, value] ->
        key = String.trim(key)
        value = String.trim(value)
        if key != "" and not String.starts_with?(key, "#") do
          System.put_env(key, value)
        end
      _ -> :ok
    end
  end)
end

# -----------------------------------------------------------------------------
# Configuración de PostgreSQL desde DSN
# -----------------------------------------------------------------------------
# Usa la variable DSN del .env (formato: postgres://user:pass@host:port/db)
# -----------------------------------------------------------------------------
if dsn = System.get_env("DSN") do
  config :flash_sales, FlashSales.Repo,
    url: dsn,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10")
end

# -----------------------------------------------------------------------------
# Configuración de Redis desde variables de entorno
# -----------------------------------------------------------------------------
# Usa REDIS_ADDRES, REDIS_USER, REDIS_PASSWORD del .env
# Nota: REDIS_ADDRES tiene typo en el original, lo mantenemos por compatibilidad
# -----------------------------------------------------------------------------
if redis_address = System.get_env("REDIS_ADDRES") do
  [host, port_str] = String.split(redis_address, ":")
  port = String.to_integer(port_str)

  redis_user = System.get_env("REDIS_USER")
  redis_password = System.get_env("REDIS_PASSWORD")

  config :flash_sales, :redis,
    host: host,
    port: port,
    username: redis_user,
    password: redis_password,
    database: 0,
    name: :redix,
    pool_size: String.to_integer(System.get_env("REDIS_POOL_SIZE") || "5")
end

# -----------------------------------------------------------------------------
# Configuración específica de producción
# -----------------------------------------------------------------------------
if config_env() == :prod do
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise "SECRET_KEY_BASE no está definida"

  port = String.to_integer(System.get_env("PORT") || "4000")
  host = System.get_env("PHX_HOST") || "localhost"

  config :flash_sales, FlashSalesWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [ip: {0, 0, 0, 0}, port: port],
    secret_key_base: secret_key_base,
    server: true

  config :logger, level: String.to_atom(System.get_env("LOG_LEVEL") || "info")
end

# -----------------------------------------------------------------------------
# Configuración compartida (todos los entornos en runtime)
# -----------------------------------------------------------------------------
# Estas configuraciones se aplican en todos los entornos durante runtime.
# -----------------------------------------------------------------------------

# Configuración de timeouts para operaciones de stock
config :flash_sales, :stock_operations,
  # Timeout para operaciones atómicas de Redis (ms)
  redis_timeout: String.to_integer(System.get_env("REDIS_OPERATION_TIMEOUT") || "5000"),
  # Número máximo de reintentos para operaciones fallidas
  max_retries: String.to_integer(System.get_env("MAX_RETRIES") || "3"),
  # Backoff inicial entre reintentos (ms)
  retry_backoff: String.to_integer(System.get_env("RETRY_BACKOFF") || "100")

# Configuración del worker pool
config :flash_sales, :worker_pool,
  # Número de workers para procesar órdenes
  size: String.to_integer(System.get_env("WORKER_POOL_SIZE") || "5"),
  # Timeout máximo para procesar una orden (ms)
  order_timeout: String.to_integer(System.get_env("ORDER_TIMEOUT") || "30000")

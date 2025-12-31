# =============================================================================
# Test.exs - Configuración del entorno de testing
# =============================================================================

import Config

# Configuración de PostgreSQL para tests
# Usa una base de datos separada para no afectar desarrollo
config :flash_sales, FlashSales.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "flash_sales_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: 10

# Configuración de Redis para tests
config :flash_sales, :redis,
  host: "localhost",
  port: 6379,
  database: 1,  # Usar DB diferente para tests
  password: nil,
  name: :redix

# Configuración del Endpoint para tests
config :flash_sales, FlashSalesWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "test_secret_key_base_1234567890123456789012345678901234567890",
  server: false

# Logger en nivel :warning para tests más limpios
config :logger, level: :warning

# Inicializar plugs en runtime para tests
config :phoenix, :plug_init_mode, :runtime

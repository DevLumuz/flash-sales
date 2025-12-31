# =============================================================================
# Repo.ex - Repositorio Ecto para PostgreSQL
# =============================================================================
# Este módulo define el repositorio principal de la aplicación que maneja
# todas las operaciones de base de datos con PostgreSQL.
# =============================================================================

defmodule FlashSales.Repo do
  @moduledoc """
  Repositorio Ecto para la base de datos PostgreSQL.

  Este módulo es el punto de entrada para todas las operaciones de base de datos.
  Utiliza un pool de conexiones para manejar múltiples queries concurrentes.

  ## Configuración

  La configuración se define en `config/dev.exs` y `config/runtime.exs`:

      config :flash_sales, FlashSales.Repo,
        username: "postgres",
        password: "postgres",
        hostname: "localhost",
        database: "flash_sales_dev",
        pool_size: 10

  ## Uso

      # Queries simples
      FlashSales.Repo.all(from p in "products", select: p.name)

      # Transacciones
      FlashSales.Repo.transaction(fn ->
        # operaciones atómicas
      end)

  ## Pool de conexiones

  El pool de conexiones permite reutilizar conexiones a la base de datos,
  mejorando el rendimiento en escenarios de alta concurrencia.
  """

  use Ecto.Repo,
    otp_app: :flash_sales,
    adapter: Ecto.Adapters.Postgres
end

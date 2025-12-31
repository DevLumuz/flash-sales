# =============================================================================
# Repo.ex - Ecto repository for PostgreSQL
# =============================================================================
# This module defines the main application repository that handles
# all database operations with PostgreSQL.
# =============================================================================

defmodule FlashSales.Repo do
  @moduledoc """
  Ecto repository for the PostgreSQL database.

  This module is the entry point for all database operations.
  It uses a connection pool to handle multiple concurrent queries.

  ## Configuration

  Configuration is defined in `config/dev.exs` and `config/runtime.exs`:

      config :flash_sales, FlashSales.Repo,
        username: "postgres",
        password: "postgres",
        hostname: "localhost",
        database: "flash_sales_dev",
        pool_size: 10

  ## Usage

      # Simple queries
      FlashSales.Repo.all(from p in "products", select: p.name)

      # Transactions
      FlashSales.Repo.transaction(fn ->
        # atomic operations
      end)

  ## Connection pool

  The connection pool allows reusing database connections,
  improving performance in high concurrency scenarios.
  """

  use Ecto.Repo,
    otp_app: :flash_sales,
    adapter: Ecto.Adapters.Postgres
end

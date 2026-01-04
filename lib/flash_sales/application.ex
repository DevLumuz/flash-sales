# =============================================================================
# Application.ex - Main OTP application module
# =============================================================================
# This module defines the supervision tree for the Flash Sales application.
# It starts all necessary processes: Repo, Redis, PubSub, Endpoint, and Workers.
# =============================================================================

defmodule FlashSales.Application do
  @moduledoc """
  OTP application module for Flash Sales.

  Defines the supervision tree that starts and supervises all processes
  required for the flash sales system to function.

  ## Supervised processes

  1. **FlashSales.Repo** - PostgreSQL connection pool
  2. **Redix** - Redis connection for cache and queue
  3. **Phoenix.PubSub** - Pub/sub system for inter-process communication
  4. **FlashSalesWeb.Endpoint** - Phoenix HTTP server
  5. **FlashSales.Services.OrderWorker** - Workers for processing orders

  ## Supervision strategy

  Uses `:one_for_one` - if a child process fails, only that process is restarted.
  """

  use Application

  require Logger

  @impl true
  def start(_type, _args) do
    # Load .env from parent directory (shared with Go version)
    load_parent_env()

    # Get Redis configuration
    redis_config = Application.get_env(:flash_sales, :redis, [])

    # For Redis Cloud: use password and username
    redis_host = Keyword.get(redis_config, :host, "localhost")
    redis_port = Keyword.get(redis_config, :port, 6379)
    redis_password = Keyword.get(redis_config, :password)
    redis_username = Keyword.get(redis_config, :username) || "default"

    # Build Redis URI with URL-encoded password
    encoded_password = URI.encode_www_form(redis_password || "")
    redis_uri = "redis://#{redis_username}:#{encoded_password}@#{redis_host}:#{redis_port}/0"

    Logger.info("Connecting to Redis: #{redis_host}:#{redis_port} (user: #{redis_username})")

    # Number of Redis connections (one per worker + extras for cache)
    worker_count = Application.get_env(:flash_sales, :worker_pool, [])
                   |> Keyword.get(:size, 3)

    # Create Redis connections: one main for cache and one per worker
    redis_children = [
      # Main connection for cache operations
      Supervisor.child_spec(
        {Redix, {redis_uri, [name: :redix, sync_connect: true]}},
        id: :redix_main
      )
    ] ++ for i <- 1..worker_count do
      # Dedicated connections for workers (blocking BRPOPLPUSH)
      Supervisor.child_spec(
        {Redix, {redis_uri, [name: :"redix_worker_#{i}", sync_connect: true]}},
        id: :"redix_worker_#{i}"
      )
    end

    children =
      # Ecto repository (PostgreSQL)
      [FlashSales.Repo] ++
      # Redis connections (main + one per worker)
      redis_children ++
      [
        # PubSub system
        {Phoenix.PubSub, name: FlashSales.PubSub},

        # HTTP endpoint
        FlashSalesWeb.Endpoint,

        # Workers for processing orders
        worker_supervisor_spec()
      ]

    opts = [strategy: :one_for_one, name: FlashSales.Supervisor]
    Logger.info("Starting Flash Sales application...")
    Supervisor.start_link(children, opts)
  end

  # Loads .env from current or parent directory
  defp load_parent_env do
    current_env = Path.join([File.cwd!(), ".env"])

    if File.exists?(current_env) do
      Logger.info("Loading configuration from #{current_env}")

      current_env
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

      # Apply Redis configuration
      if redis_address = System.get_env("REDIS_ADDRES") do
        [host, port_str] = String.split(redis_address, ":")
        port = String.to_integer(port_str)

        Application.put_env(:flash_sales, :redis,
          host: host,
          port: port,
          username: System.get_env("REDIS_USER"),
          password: System.get_env("REDIS_PASSWORD"),
          database: 0,
          ssl: false,
          name: :redix
        )

        Logger.info("Redis configured: #{host}:#{port}")
      end
    end
  end

  @impl true
  def config_change(changed, _new, removed) do
    FlashSalesWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  # Worker supervisor specification
  defp worker_supervisor_spec do
    %{
      id: FlashSales.WorkerSupervisor,
      start: {Supervisor, :start_link, [worker_children(), [strategy: :one_for_one]]},
      type: :supervisor
    }
  end

  # List of workers to start
  # You can adjust the number of workers based on expected load
  defp worker_children do
    worker_count = Application.get_env(:flash_sales, :worker_pool, [])
                   |> Keyword.get(:size, 3)

    for i <- 1..worker_count do
      Supervisor.child_spec(
        {FlashSales.Services.OrderWorker, name: :"order_worker_#{i}"},
        id: :"order_worker_#{i}"
      )
    end
  end
end

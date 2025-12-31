# =============================================================================
# Application.ex - Módulo principal de la aplicación OTP
# =============================================================================
# Este módulo define el árbol de supervisión de la aplicación Flash Sales.
# Inicia todos los procesos necesarios: Repo, Redis, PubSub, Endpoint y Workers.
# =============================================================================

defmodule FlashSales.Application do
  @moduledoc """
  Módulo de aplicación OTP para Flash Sales.

  Define el árbol de supervisión que inicia y supervisa todos los procesos
  necesarios para el funcionamiento del sistema de ventas flash.

  ## Procesos supervisados

  1. **FlashSales.Repo** - Pool de conexiones a PostgreSQL
  2. **Redix** - Conexión a Redis para caché y cola
  3. **Phoenix.PubSub** - Sistema de pub/sub para comunicación entre procesos
  4. **FlashSalesWeb.Endpoint** - Servidor HTTP Phoenix
  5. **FlashSales.Services.OrderWorker** - Workers para procesar órdenes

  ## Estrategia de supervisión

  Usa `:one_for_one` - si un proceso hijo falla, solo ese proceso se reinicia.
  """

  use Application

  require Logger

  @impl true
  def start(_type, _args) do
    # Cargar .env del directorio padre (compartido con versión Go)
    load_parent_env()

    # Obtener configuración de Redis
    redis_config = Application.get_env(:flash_sales, :redis, [])

    # Para Redis Cloud: usar password y username
    redis_host = Keyword.get(redis_config, :host, "localhost")
    redis_port = Keyword.get(redis_config, :port, 6379)
    redis_password = Keyword.get(redis_config, :password)
    redis_username = Keyword.get(redis_config, :username) || "default"

    # Construir URI de Redis con password URL-encoded
    encoded_password = URI.encode_www_form(redis_password || "")
    redis_uri = "redis://#{redis_username}:#{encoded_password}@#{redis_host}:#{redis_port}/0"
    
    Logger.info("Conectando a Redis: #{redis_host}:#{redis_port} (usuario: #{redis_username})")

    # Número de conexiones Redis (una por worker + extras para cache)
    worker_count = Application.get_env(:flash_sales, :worker_pool, [])
                   |> Keyword.get(:size, 3)
    
    # Crear conexiones Redis: una principal para cache y una por cada worker
    redis_children = [
      # Conexión principal para operaciones de cache
      Supervisor.child_spec(
        {Redix, {redis_uri, [name: :redix, sync_connect: true]}},
        id: :redix_main
      )
    ] ++ for i <- 1..worker_count do
      # Conexiones dedicadas para workers (BRPOPLPUSH bloqueante)
      Supervisor.child_spec(
        {Redix, {redis_uri, [name: :"redix_worker_#{i}", sync_connect: true]}},
        id: :"redix_worker_#{i}"
      )
    end

    children = 
      # Repositorio Ecto (PostgreSQL)
      [FlashSales.Repo] ++
      # Conexiones Redis (principal + una por worker)
      redis_children ++
      [
        # Sistema PubSub
        {Phoenix.PubSub, name: FlashSales.PubSub},

        # Endpoint HTTP
        FlashSalesWeb.Endpoint,

        # Workers para procesar órdenes
        worker_supervisor_spec()
      ]

    opts = [strategy: :one_for_one, name: FlashSales.Supervisor]
    Logger.info("Iniciando aplicación Flash Sales...")
    Supervisor.start_link(children, opts)
  end

  # Carga el .env del directorio padre
  defp load_parent_env do
    parent_env = Path.join([File.cwd!(), "..", ".env"])

    if File.exists?(parent_env) do
      Logger.info("Cargando configuración desde #{parent_env}")

      parent_env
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

      # Aplicar configuración de Redis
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

        Logger.info("Redis configurado: #{host}:#{port}")
      end
    end
  end

  @impl true
  def config_change(changed, _new, removed) do
    FlashSalesWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  # Especificación del supervisor de workers
  defp worker_supervisor_spec do
    %{
      id: FlashSales.WorkerSupervisor,
      start: {Supervisor, :start_link, [worker_children(), [strategy: :one_for_one]]},
      type: :supervisor
    }
  end

  # Lista de workers a iniciar
  # Puedes ajustar el número de workers según la carga esperada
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

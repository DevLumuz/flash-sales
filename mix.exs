# =============================================================================
# Mix.exs - Archivo de configuración principal del proyecto Elixir/Phoenix
# =============================================================================
# Este archivo define las dependencias, configuración de compilación y
# metadatos del proyecto Flash Sales en su versión Elixir.
# =============================================================================

defmodule FlashSales.MixProject do
  use Mix.Project

  # ---------------------------------------------------------------------------
  # Configuración del proyecto
  # ---------------------------------------------------------------------------
  # Define los metadatos principales: nombre, versión, versión de Elixir,
  # directorio de compilación y configuración de la aplicación OTP.
  # ---------------------------------------------------------------------------
  def project do
    [
      app: :flash_sales,
      version: "0.1.0",
      elixir: "~> 1.14",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps()
    ]
  end

  # ---------------------------------------------------------------------------
  # Configuración de la aplicación OTP
  # ---------------------------------------------------------------------------
  # Define las aplicaciones que deben iniciarse junto con flash_sales
  # y el módulo principal de la aplicación.
  # ---------------------------------------------------------------------------
  def application do
    [
      mod: {FlashSales.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  # ---------------------------------------------------------------------------
  # Rutas de compilación por entorno
  # ---------------------------------------------------------------------------
  # En test incluimos el directorio "test/support" para helpers de pruebas.
  # En otros entornos solo compilamos "lib".
  # ---------------------------------------------------------------------------
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # ---------------------------------------------------------------------------
  # Dependencias del proyecto
  # ---------------------------------------------------------------------------
  # Todas las librerías externas necesarias para el funcionamiento del sistema.
  # ---------------------------------------------------------------------------
  defp deps do
    [
      # Framework web Phoenix (sin LiveView, solo API JSON)
      # Proporciona el router, controladores y pipeline HTTP
      {:phoenix, "~> 1.7"},

      # Integración de Ecto con Phoenix
      # Facilita el uso de Ecto en contextos Phoenix
      {:phoenix_ecto, "~> 4.4"},

      # Ecto SQL - Adaptador SQL para Ecto
      # Permite ejecutar queries SQL y migraciones
      {:ecto_sql, "~> 3.10"},

      # Driver PostgreSQL para Ecto
      # Conexión nativa a PostgreSQL con soporte para tipos especiales
      {:postgrex, ">= 0.0.0"},

      # Cliente Redis para Elixir
      # Usado para cache atómico de stock y cola de mensajes
      {:redix, "~> 1.2"},

      # Codificador/Decodificador JSON de alto rendimiento
      # Usado para serializar respuestas API y mensajes de cola
      {:jason, "~> 1.4"},

      # Servidor HTTP Bandit (recomendado para Phoenix 1.7+)
      # Servidor web de alto rendimiento para Phoenix
      {:bandit, "~> 1.2"},

      # Generación de UUIDs
      # Para identificadores únicos de órdenes y productos
      {:elixir_uuid, "~> 1.2"},

      # ---------------------------------------------------------------------------
      # Dependencias de desarrollo y testing
      # ---------------------------------------------------------------------------

      # Recarga automática de código en desarrollo
      {:phoenix_live_reload, "~> 1.2", only: :dev},

      # Herramientas de análisis estático de código
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},

      # Herramientas de debugging
      {:dialyxir, "~> 1.3", only: [:dev], runtime: false}
    ]
  end

  # ---------------------------------------------------------------------------
  # Aliases de Mix
  # ---------------------------------------------------------------------------
  # Comandos personalizados para tareas comunes del proyecto.
  # ---------------------------------------------------------------------------
  defp aliases do
    [
      # Configura la base de datos: crea, migra y carga seeds
      setup: ["deps.get", "ecto.setup"],

      # Comandos de Ecto agrupados
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],

      # Ejecuta tests con base de datos limpia
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"]
    ]
  end
end

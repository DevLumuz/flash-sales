# =============================================================================
# .formatter.exs - Configuración del formateador de código Elixir
# =============================================================================
# Este archivo configura `mix format` para mantener un estilo de código
# consistente en todo el proyecto. Se ejecuta automáticamente con:
#   mix format
# O para verificar sin modificar:
#   mix format --check-formatted
# =============================================================================

[
  # ---------------------------------------------------------------------------
  # Plugins de formateo
  # ---------------------------------------------------------------------------
  # Plugins adicionales para formatear tipos de archivo específicos.
  # Phoenix incluye un plugin para formatear archivos .heex (no usado en API).
  # ---------------------------------------------------------------------------
  plugins: [],

  # ---------------------------------------------------------------------------
  # Archivos a formatear
  # ---------------------------------------------------------------------------
  # Lista de patrones glob que indican qué archivos debe formatear mix format.
  # Incluye todos los archivos .ex y .exs del proyecto.
  # ---------------------------------------------------------------------------
  inputs: [
    # Archivos de configuración en la raíz
    "{mix,.formatter,.credo}.exs",
    # Archivos de configuración del proyecto
    "{config,lib,test}/**/*.{ex,exs}",
    # Scripts en el directorio priv
    "priv/**/*.exs"
  ],

  # ---------------------------------------------------------------------------
  # Archivos a excluir
  # ---------------------------------------------------------------------------
  # Patrones de archivos que no deben ser formateados.
  # ---------------------------------------------------------------------------
  # exclude: [],

  # ---------------------------------------------------------------------------
  # Ancho de línea
  # ---------------------------------------------------------------------------
  # Número máximo de caracteres por línea antes de hacer wrap.
  # El estándar de Elixir es 98 caracteres.
  # ---------------------------------------------------------------------------
  line_length: 98,

  # ---------------------------------------------------------------------------
  # Importación de dependencias para formateo
  # ---------------------------------------------------------------------------
  # Permite que el formateador conozca las macros de las dependencias
  # para formatearlas correctamente.
  # ---------------------------------------------------------------------------
  import_deps: [
    # Macros de Ecto (schema, field, belongs_to, etc.)
    :ecto,
    # Macros de Ecto SQL (migrations)
    :ecto_sql,
    # Macros de Phoenix (router, controller, etc.)
    :phoenix
  ],

  # ---------------------------------------------------------------------------
  # Subdirectorios con configuración local
  # ---------------------------------------------------------------------------
  # Permite que subdirectorios tengan su propio .formatter.exs
  # ---------------------------------------------------------------------------
  subdirectories: [
    "priv/*/migrations"
  ],

  # ---------------------------------------------------------------------------
  # Locals without parens
  # ---------------------------------------------------------------------------
  # Funciones que pueden llamarse sin paréntesis (estilo DSL).
  # Útil para macros de Ecto y Phoenix que se ven mejor sin paréntesis.
  # ---------------------------------------------------------------------------
  locals_without_parens: [
    # Macros de Ecto Schema
    field: 2,
    field: 3,
    belongs_to: 2,
    belongs_to: 3,
    has_one: 2,
    has_one: 3,
    has_many: 2,
    has_many: 3,
    many_to_many: 2,
    many_to_many: 3,
    embeds_one: 2,
    embeds_one: 3,
    embeds_many: 2,
    embeds_many: 3,

    # Macros de Ecto Migration
    add: 2,
    add: 3,
    modify: 2,
    modify: 3,
    remove: 1,
    remove: 2,
    create: 1,
    create: 2,
    drop: 1,
    drop: 2,

    # Macros de Phoenix Router
    plug: 1,
    plug: 2,
    pipe_through: 1,
    get: 2,
    get: 3,
    post: 2,
    post: 3,
    put: 2,
    put: 3,
    patch: 2,
    patch: 3,
    delete: 2,
    delete: 3,
    resources: 2,
    resources: 3,
    resources: 4,
    forward: 2,
    forward: 3,
    forward: 4
  ]
]

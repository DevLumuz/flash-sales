# =============================================================================
# Prod.exs - Configuración del entorno de producción
# =============================================================================
# Configuración base para producción. Los valores sensibles se configuran
# en runtime.exs usando variables de entorno.
# =============================================================================

import Config

# Configuración del Endpoint para producción
config :flash_sales, FlashSalesWeb.Endpoint,
  # No incluir información de debug en errores
  debug_errors: false,
  # Habilitar caché de código
  code_reloader: false,
  # Verificar origen de requests
  check_origin: true

# Logger en nivel :info para producción
config :logger, level: :info

# Formato de logs estructurado para producción
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id, :user_id, :order_id]

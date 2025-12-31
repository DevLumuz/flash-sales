# =============================================================================
# HealthController.ex - Controller para health checks
# =============================================================================
# Endpoint simple para verificar que la aplicación está funcionando.
# Útil para load balancers, Kubernetes y monitoreo.
# =============================================================================

defmodule FlashSalesWeb.HealthController do
  @moduledoc """
  Controller para health checks.

  Proporciona un endpoint simple para verificar el estado de la aplicación.
  Útil para:
  - Load balancers (AWS ALB, nginx, etc.)
  - Kubernetes liveness/readiness probes
  - Sistemas de monitoreo

  ## Endpoint

  - `GET /health` - Verificar estado de la aplicación
  """

  use FlashSalesWeb, :controller

  @doc """
  Verifica el estado de la aplicación.

  ## Request

      GET /health

  ## Response (200 OK)

      {
        "status": "ok",
        "service": "flash_sales",
        "timestamp": "2024-01-15T10:30:00Z"
      }
  """
  def check(conn, _params) do
    conn
    |> put_status(:ok)
    |> json(%{
      status: "ok",
      service: "flash_sales",
      timestamp: DateTime.utc_now()
    })
  end
end

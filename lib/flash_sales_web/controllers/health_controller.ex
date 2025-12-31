# =============================================================================
# HealthController.ex - Controller for health checks
# =============================================================================
# Simple endpoint to verify that the application is running.
# Useful for load balancers, Kubernetes, and monitoring.
# =============================================================================

defmodule FlashSalesWeb.HealthController do
  @moduledoc """
  Controller for health checks.

  Provides a simple endpoint to verify the application status.
  Useful for:
  - Load balancers (AWS ALB, nginx, etc.)
  - Kubernetes liveness/readiness probes
  - Monitoring systems

  ## Endpoint

  - `GET /health` - Check application status
  """

  use FlashSalesWeb, :controller

  @doc """
  Checks the application status.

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

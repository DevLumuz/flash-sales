# =============================================================================
# ErrorJSON.ex - Renderizador de errores en formato JSON
# =============================================================================

defmodule FlashSalesWeb.ErrorJSON do
  @moduledoc """
  Renderizador de errores en formato JSON.
  Phoenix lo usa automáticamente cuando ocurren errores HTTP.
  """

  @doc """
  Renderiza errores HTTP basándose en el template.
  
  - "404.json" -> %{errors: %{detail: "Not Found"}}
  - "500.json" -> %{errors: %{detail: "Internal Server Error"}}
  """
  def render(template, _assigns) do
    %{errors: %{detail: Phoenix.Controller.status_message_from_template(template)}}
  end
end

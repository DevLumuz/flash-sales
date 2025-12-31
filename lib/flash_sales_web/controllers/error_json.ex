# =============================================================================
# ErrorJSON.ex - JSON error renderer
# =============================================================================

defmodule FlashSalesWeb.ErrorJSON do
  @moduledoc """
  JSON error renderer.
  Phoenix uses this automatically when HTTP errors occur.
  """

  @doc """
  Renders HTTP errors based on the template.

  - "404.json" -> %{errors: %{detail: "Not Found"}}
  - "500.json" -> %{errors: %{detail: "Internal Server Error"}}
  """
  def render(template, _assigns) do
    %{errors: %{detail: Phoenix.Controller.status_message_from_template(template)}}
  end
end

defmodule JukeboxdWeb.FallbackController do
  @moduledoc "Transforma os `{:error, ...}` dos contextos em páginas de erro."
  use JukeboxdWeb, :controller

  def call(conn, {:error, :not_found}), do: error_page(conn, :not_found, :"404")
  def call(conn, {:error, :forbidden}), do: error_page(conn, :forbidden, :"403")

  defp error_page(conn, status, template) do
    conn
    |> put_status(status)
    |> put_view(html: JukeboxdWeb.ErrorHTML)
    |> render(template)
  end
end

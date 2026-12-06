defmodule JukeboxdWeb.AvatarController do
  use JukeboxdWeb, :controller

  alias JukeboxdWeb.AvatarStorage

  @doc "GET /uploads/avatars/:file — cada envio gera um nome novo, então o cache pode ser longo."
  def show(conn, %{"file" => file}) do
    case AvatarStorage.fetch(file) do
      {content_type, data} ->
        conn
        |> put_resp_content_type(content_type, nil)
        |> put_resp_header("cache-control", "public, max-age=31536000, immutable")
        |> send_resp(200, data)

      nil ->
        send_resp(conn, 404, "")
    end
  end
end

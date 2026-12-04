defmodule JukeboxdWeb.DiaryController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Library
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "POST /api/diary  {albumId, listenedOn?: 'YYYY-MM-DD', note?}"
  def create(conn, params) do
    attrs = %{
      "listened_on" => params["listenedOn"] || params["listened_on"],
      "note" => params["note"]
    }

    with {:ok, entry} <- Library.log_entry(conn.assigns.current_user, params["albumId"], attrs) do
      conn |> put_status(:created) |> json(%{data: Serializers.diary_entry(entry)})
    end
  end

  @doc "DELETE /api/diary/:id"
  def delete(conn, %{"id" => id}) do
    with :ok <- Library.delete_entry(conn.assigns.current_user, id) do
      send_resp(conn, :no_content, "")
    end
  end
end

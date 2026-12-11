defmodule JukeboxdWeb.DiaryController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Library
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "POST /api/diary: escuta de álbum (com `rating` opcional, gravado junto) ou de faixa."
  def create(conn, params) do
    attrs = %{
      "listened_on" => params["listenedOn"] || params["listened_on"],
      "note" => params["note"]
    }

    with {:ok, data} <- log(conn.assigns.current_user, params, attrs) do
      conn |> put_status(:created) |> json(%{data: data})
    end
  end

  defp log(user, %{"trackId" => track_id}, attrs) when not is_nil(track_id) do
    with {:ok, entry} <- Library.log_track_entry(user, track_id, attrs),
         do: {:ok, Serializers.track_diary_entry(entry)}
  end

  defp log(user, params, attrs) do
    with {:ok, entry} <- Library.log_entry(user, params["albumId"], attrs, params["rating"]),
         do: {:ok, Serializers.diary_entry(entry)}
  end

  @doc "DELETE /api/diary/:id"
  def delete(conn, %{"id" => id}) do
    with :ok <- Library.delete_entry(conn.assigns.current_user, id) do
      send_resp(conn, :no_content, "")
    end
  end
end

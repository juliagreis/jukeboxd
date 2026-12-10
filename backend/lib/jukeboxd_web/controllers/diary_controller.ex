defmodule JukeboxdWeb.DiaryController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Library, Repo, Reviews}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "POST /api/diary  {albumId, listenedOn?: 'YYYY-MM-DD', note?, rating?: 0.5..5 (só álbum; grava também a nota do álbum)}"
  def create(conn, params) do
    attrs = %{
      "listened_on" => params["listenedOn"] || params["listened_on"],
      "note" => params["note"]
    }

    user = conn.assigns.current_user

    result =
      cond do
        params["trackId"] ->
          Library.log_track_entry(user, params["trackId"], attrs)

        # nota e escuta juntas: se uma falhar, nenhuma fica gravada
        not is_nil(params["rating"]) ->
          Repo.transaction(fn ->
            with {:ok, _} <- Reviews.rate_album(user, params["albumId"], params["rating"]),
                 {:ok, entry} <- Library.log_entry(user, params["albumId"], attrs) do
              entry
            else
              {:error, reason} -> Repo.rollback(reason)
            end
          end)

        true ->
          Library.log_entry(user, params["albumId"], attrs)
      end

    with {:ok, entry} <- result do
      serialized =
        if params["trackId"],
          do: Serializers.track_diary_entry(entry),
          else: Serializers.diary_entry(entry)

      conn |> put_status(:created) |> json(%{data: serialized})
    end
  end

  @doc "DELETE /api/diary/:id"
  def delete(conn, %{"id" => id}) do
    with :ok <- Library.delete_entry(conn.assigns.current_user, id) do
      send_resp(conn, :no_content, "")
    end
  end
end

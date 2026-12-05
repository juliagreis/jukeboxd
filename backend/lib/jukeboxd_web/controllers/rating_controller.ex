defmodule JukeboxdWeb.RatingController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Reviews}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "PUT /api/albums/:id/rating  {value: 0.5..5}  — cria ou altera a nota"
  def upsert(conn, %{"id" => album_id} = params) do
    with {:ok, rating} <-
           Reviews.rate_album(conn.assigns.current_user, album_id, params["value"]),
         {:ok, album} <- Catalog.fetch_album(album_id) do
      json(conn, %{data: %{value: rating.value, album: Serializers.album(album)}})
    end
  end

  @doc "DELETE /api/albums/:id/rating"
  def delete(conn, %{"id" => album_id}) do
    with :ok <- Reviews.delete_rating(conn.assigns.current_user, album_id),
         {:ok, album} <- Catalog.fetch_album(album_id) do
      json(conn, %{data: %{value: nil, album: Serializers.album(album)}})
    end
  end

  @doc "PUT /api/tracks/:id/rating {value: 0.5..5}"
  def upsert_track(conn, %{"id" => track_id} = params) do
    with {:ok, rating} <- Reviews.rate_track(conn.assigns.current_user, track_id, params["value"]) do
      json(conn, %{data: %{value: rating.value}})
    end
  end

  def delete_track(conn, %{"id" => track_id}) do
    with :ok <- Reviews.delete_track_rating(conn.assigns.current_user, track_id) do
      json(conn, %{data: %{value: nil}})
    end
  end
end

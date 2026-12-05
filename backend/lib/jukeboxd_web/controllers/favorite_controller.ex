defmodule JukeboxdWeb.FavoriteController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Library
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "PUT /api/albums/:id/favorite"
  def add(conn, %{"id" => album_id}) do
    with {:ok, _album} <- Library.add_favorite(conn.assigns.current_user, album_id) do
      json(conn, %{data: %{favorited: true}})
    end
  end

  @doc "DELETE /api/albums/:id/favorite"
  def remove(conn, %{"id" => album_id}) do
    with :ok <- Library.remove_favorite(conn.assigns.current_user, album_id) do
      json(conn, %{data: %{favorited: false}})
    end
  end

  def add_track(conn, %{"id" => track_id}) do
    with {:ok, track} <- Library.add_track_favorite(conn.assigns.current_user, track_id) do
      json(conn, %{data: %{favorited: true, track: Serializers.track_detail(track)}})
    end
  end

  def remove_track(conn, %{"id" => track_id}) do
    with :ok <- Library.remove_track_favorite(conn.assigns.current_user, track_id) do
      json(conn, %{data: %{favorited: false}})
    end
  end
end

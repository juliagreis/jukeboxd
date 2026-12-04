defmodule JukeboxdWeb.FavoriteController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Library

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
end

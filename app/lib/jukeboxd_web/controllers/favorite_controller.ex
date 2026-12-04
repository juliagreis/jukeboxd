defmodule JukeboxdWeb.FavoriteController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Library

  action_fallback JukeboxdWeb.FallbackController

  def update(conn, %{"album_id" => album_id}) do
    with {:ok, album} <- Library.add_favorite(conn.assigns.current_user, album_id) do
      conn |> put_flash(:info, "Álbum favoritado.") |> redirect(to: ~p"/albums/#{album.id}")
    end
  end

  def delete(conn, %{"album_id" => album_id}) do
    with {:ok, album} <- Library.remove_favorite(conn.assigns.current_user, album_id) do
      conn
      |> put_flash(:info, "Álbum removido dos favoritos.")
      |> redirect(to: ~p"/albums/#{album.id}")
    end
  end
end

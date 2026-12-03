defmodule JukeboxdWeb.AlbumController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Reviews}

  action_fallback JukeboxdWeb.FallbackController

  def show(conn, %{"id" => id}) do
    with {:ok, album} <- Catalog.fetch_album(id) do
      render(conn, :show,
        page_title: album.title,
        album: album,
        tracks: Catalog.list_tracks(album.id),
        related: Catalog.related_albums(album),
        reviews: Reviews.list_reviews(album.id)
      )
    end
  end
end

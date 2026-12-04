defmodule JukeboxdWeb.AlbumController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Library, Reviews}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/albums?q=&genre=&artist_id=&sort=rating|year|popular|title&page=&limit="
  def index(conn, params) do
    json(conn, %{data: params |> Catalog.list_albums() |> Enum.map(&Serializers.album/1)})
  end

  @doc "GET /api/genres"
  def genres(conn, _params), do: json(conn, %{data: Catalog.list_genres()})

  @doc "GET /api/albums/:id — se houver login, inclui `userRating` e `favorited`."
  def show(conn, %{"id" => id}) do
    with {:ok, album} <- Catalog.fetch_album(id),
         {:ok, album} <- Catalog.ensure_synced(album) do
      extras = viewer_extras(conn.assigns.current_user, album)
      json(conn, %{data: Serializers.album(album, extras)})
    end
  end

  @doc "GET /api/albums/:id/tracks"
  def tracks(conn, %{"id" => id}) do
    with {:ok, album} <- Catalog.fetch_album(id),
         {:ok, album} <- Catalog.ensure_synced(album) do
      json(conn, %{data: album.id |> Catalog.list_tracks() |> Enum.map(&Serializers.track/1)})
    end
  end

  @doc "GET /api/albums/:id/related"
  def related(conn, %{"id" => id}) do
    with {:ok, album} <- Catalog.fetch_album(id) do
      related = Catalog.related_albums(album)

      json(conn, %{
        data: %{
          moreFromArtist: Enum.map(related.more_from_artist, &Serializers.album/1),
          sameGenre: Enum.map(related.same_genre, &Serializers.album/1)
        }
      })
    end
  end

  defp viewer_extras(nil, _album), do: %{}

  defp viewer_extras(user, album) do
    %{
      userRating: Reviews.get_user_rating_value(user.id, album.id),
      favorited: Library.favorited?(user.id, album.id)
    }
  end
end

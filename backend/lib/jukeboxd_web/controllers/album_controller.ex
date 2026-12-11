defmodule JukeboxdWeb.AlbumController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Library, Reviews, Social}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/albums?q=&genre=&artist_id=&sort=rating|year|popular|title&page=&limit="
  def index(conn, params) do
    json(conn, %{
      data: params |> home_launches() |> Catalog.list_albums() |> Enum.map(&Serializers.album/1)
    })
  end

  # `sort=year` sem q/genre/artist_id é a lista "Lançamentos recentes" da home: só com capa e sem duplicados
  defp home_launches(%{"sort" => "year"} = params)
       when not is_map_key(params, "q") and not is_map_key(params, "genre") and
              not is_map_key(params, "artist_id"),
       do: Map.put(params, "covered", "1")

  defp home_launches(params), do: params

  @doc "GET /api/covers/:mbid: redireciona para a capa da Deezer, ou para o placeholder."
  def cover(conn, %{"mbid" => mbid}) do
    case Catalog.deezer_cover_for(mbid) do
      nil -> redirect(conn, to: "/images/cover-placeholder.svg")
      url -> redirect(conn, external: url)
    end
  end

  @doc "GET /api/genres"
  def genres(conn, _params), do: json(conn, %{data: Catalog.list_genres()})

  @doc "GET /api/albums/:id: se houver login, inclui `userRating` e `favorited`."
  def show(conn, %{"id" => id}) do
    with {:ok, album} <- Catalog.fetch_album(id),
         {:ok, album} <- Catalog.ensure_synced(album) do
      album = Catalog.ensure_cover(album)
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

  @doc "GET /api/albums/:id/friends: quem o visitante segue e deu nota ao álbum (visitante: [])."
  def friends(conn, %{"id" => id}) do
    with {:ok, album} <- Catalog.fetch_album(id) do
      json(conn, %{data: friends_ratings(conn.assigns.current_user, album)})
    end
  end

  defp friends_ratings(nil, _album), do: []

  defp friends_ratings(user, album) do
    for %{user: u, rating: rating} <- Social.friends_ratings(user, album.id),
        do: %{user: Serializers.user(u), rating: rating}
  end

  defp viewer_extras(nil, _album), do: %{}

  defp viewer_extras(user, album) do
    %{
      userRating: Reviews.get_user_rating_value(user.id, album.id),
      favorited: Library.favorited?(user.id, album.id)
    }
  end
end

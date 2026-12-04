defmodule Jukeboxd.Catalog do
  @moduledoc """
  Contexto do catálogo musical (artistas, álbuns, faixas).

  Hoje o catálogo é populado por `priv/repo/seeds.exs`. A integração com o
  MusicBrainz entra aqui depois: o contexto passará a gravar (upsert por `mbid`)
  o que for buscado na API externa.
  """

  import Ecto.Query, warn: false

  alias Jukeboxd.Repo
  alias Jukeboxd.Pagination
  alias Jukeboxd.Catalog.{Album, Artist, Track}
  alias Jukeboxd.Catalog.Sync

  ## Álbuns

  def fetch_album(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Album{} = album <- Repo.get(Album, uuid) do
      {:ok, Repo.preload(album, :artist)}
    else
      _ -> {:error, :not_found}
    end
  end

  @doc """
  Lista álbuns. Parâmetros aceitos (todos opcionais, vindos da query string):
  `q` (título ou artista), `genre`, `artist_id`, `sort` (rating | year | popular | title),
  `limit` e `page`.
  """
  def list_albums(params \\ %{}) do
    {limit, offset} = Pagination.limit_offset(params)

    base_albums()
    |> filter_q(params["q"])
    |> filter_genre(params["genre"])
    |> filter_artist(params["artist_id"])
    |> sort(params["sort"])
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  def list_genres do
    Repo.all(
      from(a in Album,
        where: not is_nil(a.genre),
        distinct: true,
        select: a.genre,
        order_by: a.genre
      )
    )
  end

  def list_tracks(album_id) do
    Repo.all(from(t in Track, where: t.album_id == ^album_id, order_by: t.position))
  end

  @doc "Outros álbuns do mesmo artista e álbuns do mesmo gênero (barra lateral da página do álbum)."
  def related_albums(%Album{} = album, limit \\ 6) do
    more_from_artist =
      base_albums()
      |> where([album: a], a.artist_id == ^album.artist_id and a.id != ^album.id)
      |> order_by([album: a], desc: a.release_year)
      |> limit(^limit)
      |> Repo.all()

    same_genre =
      case album.genre do
        nil ->
          []

        genre ->
          base_albums()
          |> where([album: a], a.genre == ^genre and a.artist_id != ^album.artist_id)
          |> order_by([album: a], desc: a.rating_avg)
          |> limit(^limit)
          |> Repo.all()
      end

    %{more_from_artist: more_from_artist, same_genre: same_genre}
  end

  ## Artistas

  def list_artists(params \\ %{}) do
    {limit, offset} = Pagination.limit_offset(params)

    Artist
    |> filter_artist_name(params["q"])
    |> order_by([ar], ar.name)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  def fetch_artist(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Artist{} = artist <- Repo.get(Artist, uuid) do
      {:ok, artist}
    else
      _ -> {:error, :not_found}
    end
  end

  def list_artist_albums(artist_id) do
    base_albums()
    |> where([album: a], a.artist_id == ^artist_id)
    |> order_by([album: a], desc: a.release_year)
    |> Repo.all()
  end

  @doc "Busca primeiro no banco; se vazio, agenda/importa o primeiro resultado MusicBrainz."
  def search(params) do
    query = params["q"] || ""
    albums = list_albums(Map.put(params, "limit", params[:limit] || params["limit"] || "20"))
    artists = list_artists(%{"q" => query, "limit" => params["limit"] || "20"})

    if albums == [] and query != "" do
      cache_key = {:music_brainz_search, String.downcase(query)}

      results =
        Cachex.fetch!(:jukeboxd_cache, cache_key, fn _ ->
          case remote_search(query) do
            {:ok, found} -> {:commit, found, ttl: :timer.minutes(10)}
            :error -> {:ignore, []}
          end
        end)

      %{albums: results, artists: artists}
    else
      %{albums: albums, artists: artists}
    end
  end

  def sync_release_group(mbid), do: Sync.sync_release_group(mbid)

  @doc "Faz lookup completo sob demanda quando o álbum veio de busca (`synced_at` nulo)."
  def ensure_synced(%Album{synced_at: nil, mbid: mbid} = album)
      when is_binary(mbid) and mbid != "" do
    case Sync.sync_release_group(mbid) do
      {:ok, synced} -> {:ok, synced}
      {:error, _reason} -> {:ok, album}
    end
  end

  def ensure_synced(%Album{} = album), do: {:ok, album}

  defp remote_search(query) do
    case Jukeboxd.MusicBrainz.client().search_release_groups(query, limit: 10) do
      {:ok, %{"release-groups" => groups}} ->
        {:ok,
         groups
         |> Enum.map(&Sync.upsert_search_hit/1)
         |> Enum.flat_map(fn
           {:ok, album} -> [album]
           _ -> []
         end)}

      _ ->
        :error
    end
  end

  ## Queries internas

  defp base_albums do
    from(a in Album,
      as: :album,
      join: ar in assoc(a, :artist),
      as: :artist,
      preload: [artist: ar]
    )
  end

  defp filter_q(query, q) when is_binary(q) and q != "" do
    pattern = like_pattern(q)

    where(
      query,
      [album: a, artist: ar],
      ilike(a.title, ^pattern) or ilike(ar.name, ^pattern)
    )
  end

  defp filter_q(query, _), do: query

  defp filter_genre(query, genre) when is_binary(genre) and genre != "",
    do: where(query, [album: a], a.genre == ^genre)

  defp filter_genre(query, _), do: query

  defp filter_artist(query, id) when is_binary(id) and id != "" do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> where(query, [album: a], a.artist_id == ^uuid)
      :error -> where(query, [album: a], false)
    end
  end

  defp filter_artist(query, _), do: query

  defp filter_artist_name(query, q) when is_binary(q) and q != "" do
    pattern = like_pattern(q)
    where(query, [ar], ilike(ar.name, ^pattern))
  end

  defp filter_artist_name(query, _), do: query

  defp sort(query, "rating"),
    do: order_by(query, [album: a], desc: a.rating_avg, desc: a.ratings_count)

  defp sort(query, "year"), do: order_by(query, [album: a], desc: a.release_year, asc: a.title)
  defp sort(query, "popular"), do: order_by(query, [album: a], desc: a.ratings_count)
  defp sort(query, _), do: order_by(query, [album: a], asc: a.title)

  # escapa %, _ e \ para que o termo digitado não vire curinga do LIKE
  defp like_pattern(term) do
    escaped = String.replace(term, ["\\", "%", "_"], fn char -> "\\" <> char end)
    "%" <> escaped <> "%"
  end
end

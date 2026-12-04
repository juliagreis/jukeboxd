defmodule Jukeboxd.Catalog do
  @moduledoc "Contexto do catálogo musical (artistas, álbuns, faixas)."

  import Ecto.Query, warn: false

  alias Jukeboxd.Repo
  alias Jukeboxd.Catalog.{Album, Artist, Track}

  # shortcut: no máximo 100 resultados por busca, trocar por paginação se o acervo crescer
  @search_limit 100

  ## Álbuns

  def fetch_album(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Album{} = album <- Repo.get(Album, uuid) do
      {:ok, Repo.preload(album, :artist)}
    else
      _ -> {:error, :not_found}
    end
  end

  @doc "Busca álbuns. Parâmetros opcionais: `q` (título ou artista), `genre` e `sort` (rating | year)."
  def list_albums(params \\ %{}) do
    pattern = like_pattern(params["q"])

    base_albums()
    |> where([album: a, artist: ar], ilike(a.title, ^pattern) or ilike(ar.name, ^pattern))
    |> filter_genre(clean(params["genre"]))
    |> sort(params["sort"], pattern)
    |> limit(@search_limit)
    |> Repo.all()
  end

  def list_genres do
    Repo.all(
      from a in Album,
        where: not is_nil(a.genre),
        distinct: true,
        select: a.genre,
        order_by: a.genre
    )
  end

  def list_tracks(album_id) do
    Repo.all(from t in Track, where: t.album_id == ^album_id, order_by: t.position)
  end

  @doc "Outros álbuns do mesmo artista e do mesmo gênero (barra lateral da página do álbum)."
  def related_albums(%Album{} = album) do
    more_from_artist =
      base_albums()
      |> where([album: a], a.artist_id == ^album.artist_id and a.id != ^album.id)
      |> sort("year", nil)
      |> limit(3)
      |> Repo.all()

    same_genre =
      base_albums()
      |> where([album: a], a.genre == ^(album.genre || "") and a.id != ^album.id)
      |> sort("rating", nil)
      |> limit(4)
      |> Repo.all()

    %{more_from_artist: more_from_artist, same_genre: same_genre}
  end

  def top_rated(limit) do
    base_albums()
    |> where([album: a], a.ratings_count > 0)
    |> sort("rating", nil)
    |> limit(^limit)
    |> Repo.all()
  end

  def most_rated(limit) do
    base_albums()
    |> order_by([album: a], desc: a.ratings_count, asc: a.title, asc: a.id)
    |> limit(^limit)
    |> Repo.all()
  end

  def newest(limit) do
    base_albums() |> sort("year", nil) |> limit(^limit) |> Repo.all()
  end

  ## Faixas e artistas

  def search_tracks(q) do
    Repo.all(
      from t in Track,
        where: ilike(t.title, ^like_pattern(q)),
        order_by: [asc: t.title, asc: t.id],
        limit: @search_limit,
        preload: [album: :artist]
    )
  end

  def search_artists(q) do
    Repo.all(
      from ar in Artist,
        left_join: a in assoc(ar, :albums),
        where: ilike(ar.name, ^like_pattern(q)),
        group_by: ar.id,
        order_by: [asc: ar.name, asc: ar.id],
        limit: @search_limit,
        select_merge: %{albums_count: count(a.id)}
    )
  end

  ## Busca por texto

  @doc "Padrão do ILIKE. Escapa %, _ e \\ para o termo digitado não virar curinga."
  def like_pattern(q) do
    escaped = String.replace(clean(q), ["\\", "%", "_"], fn char -> "\\" <> char end)
    "%" <> escaped <> "%"
  end

  @doc "Texto da busca limpo: sem o caractere nulo (o Postgres recusa), sem espaços nas pontas."
  def clean(text) when is_binary(text), do: text |> String.replace("\0", "") |> String.trim()
  def clean(_), do: ""

  ## Queries internas

  defp base_albums do
    from a in Album,
      as: :album,
      join: ar in assoc(a, :artist),
      as: :artist,
      preload: [artist: ar]
  end

  defp filter_genre(query, ""), do: query
  defp filter_genre(query, genre), do: where(query, [album: a], a.genre == ^genre)

  defp sort(query, "rating", _pattern) do
    order_by(query, [album: a],
      desc: a.rating_avg,
      desc: a.ratings_count,
      asc: a.title,
      asc: a.id
    )
  end

  defp sort(query, "year", _pattern) do
    order_by(query, [album: a], desc_nulls_last: a.release_year, asc: a.title, asc: a.id)
  end

  # relevância: primeiro os títulos que começam com o termo buscado
  defp sort(query, _relevance, "%" <> starts_with) do
    order_by(query, [album: a],
      desc: ilike(a.title, ^starts_with),
      asc: a.title,
      asc: a.id
    )
  end
end

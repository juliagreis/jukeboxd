defmodule Jukeboxd.Catalog.Sync do
  @moduledoc "Importa release-groups do MusicBrainz e grava um cache normalizado local."
  import Ecto.Query, warn: false

  alias Jukeboxd.Catalog.{Album, AlbumGenre, Artist, Genre, Track}
  alias Jukeboxd.Repo

  @doc "Lookup completo (traz gêneros e faixas) e marca `synced_at`."
  def sync_release_group(mbid) do
    with {:ok, group} <- Jukeboxd.MusicBrainz.client().release_group(mbid),
         {:ok, album} <- persist(group, now(), cover_url(group)) do
      album = maybe_sync_tracks(album, group["releases"])
      {:ok, Repo.preload(album, :artist, force: true)}
    end
  end

  @doc """
  Grava resultados de busca (já trazem título, artista e ano) sem nova chamada ao MusicBrainz.
  A capa é gravada de imediato e conferida depois, em paralelo e com timeout curto.
  """
  def upsert_search_hits(groups) do
    albums =
      Enum.map(groups, fn group ->
        with {:ok, album} <- persist(group, nil, cover_link(group["id"])),
             do: {:ok, Repo.preload(album, :artist)}
      end)

    replaced =
      albums
      |> Enum.flat_map(fn
        {:ok, a} -> [a]
        _ -> []
      end)
      |> replace_missing_covers()

    Enum.map(albums, fn
      {:ok, album} -> {:ok, %{album | cover_url: Map.get(replaced, album.id, album.cover_url)}}
      error -> error
    end)
  end

  # Sem capa no Cover Art Archive: tenta a Deezer; sem nenhuma, grava nil (vira o placeholder).
  # Devolve %{album_id => nova_capa} só dos álbuns que mudaram.
  defp replace_missing_covers(albums) do
    albums
    |> Task.async_stream(
      fn album ->
        case safe_cover_exists(album.mbid) do
          {:ok, false} ->
            {album.id, Jukeboxd.Deezer.cover_url(album.title, album.artist && album.artist.name)}

          _ ->
            :keep
        end
      end,
      max_concurrency: 3,
      timeout: 8_000,
      on_timeout: :kill_task
    )
    |> Enum.flat_map(fn
      {:ok, {id, cover}} ->
        Repo.update_all(from(a in Album, where: a.id == ^id), set: [cover_url: cover])
        [{id, cover}]

      _ ->
        []
    end)
    |> Map.new()
  end

  # um erro na conferência de capa nunca derruba a importação
  defp safe_cover_exists(mbid) do
    Jukeboxd.MusicBrainz.client().cover_exists?(mbid)
  rescue
    _ -> :error
  end

  defp persist(group, synced_at, cover_url) do
    artist_data = List.first(group["artist-credit"] || []) || %{}
    artist_name = artist_name(group)

    artist_mbid = get_in(artist_data, ["artist", "id"])
    year = group["first-release-date"] |> to_string() |> String.slice(0, 4) |> parse_year()
    genre = pick_genre(group["genres"])

    Repo.transaction(fn ->
      artist =
        Repo.insert!(%Artist{mbid: artist_mbid, name: artist_name},
          on_conflict: [set: [name: artist_name]],
          conflict_target: :mbid,
          returning: true
        )

      fields = [
        title: group["title"],
        artist_id: artist.id,
        release_year: year,
        primary_type: group["primary-type"],
        cover_url: cover_url
      ]

      # não apaga gênero nem synced_at já gravados quando a origem não os traz
      extra = Enum.reject([genre: genre, synced_at: synced_at], fn {_k, v} -> is_nil(v) end)
      updates = fields ++ extra

      album =
        Repo.insert!(struct(Album, [mbid: group["id"]] ++ updates),
          on_conflict: [set: updates],
          conflict_target: :mbid,
          returning: true
        )

      sync_genres(album.id, group["genres"])
      album
    end)
  end

  defp sync_genres(album_id, genres) when is_list(genres) and genres != [] do
    genres
    |> Enum.map(& &1["name"])
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.capitalize/1)
    |> Enum.uniq()
    |> Enum.each(fn name ->
      # Com id UUID, `on_conflict: :nothing` devolveria um id gerado no cliente que não existe no
      # banco; o upsert com `set` devolve a linha real quando o gênero já existe.
      genre =
        Repo.insert!(%Genre{name: name},
          on_conflict: [set: [name: name]],
          conflict_target: :name,
          returning: true
        )

      Repo.insert!(%AlbumGenre{album_id: album_id, genre_id: genre.id},
        on_conflict: :nothing,
        conflict_target: [:album_id, :genre_id]
      )
    end)
  end

  defp sync_genres(_album_id, _genres), do: :ok

  defp maybe_sync_tracks(album, releases) when is_list(releases) and releases != [] do
    case pick_release_id(releases) do
      nil ->
        album

      release_mbid ->
        case Jukeboxd.MusicBrainz.client().release_tracks(release_mbid) do
          {:ok, %{"media" => media}} when is_list(media) ->
            persist_tracks(album, media)

          _ ->
            album
        end
    end
  end

  defp maybe_sync_tracks(album, _releases), do: album

  defp pick_release_id(releases) do
    official = Enum.find(releases, fn r -> r["status"] == "Official" end)
    chosen = official || List.first(releases)
    chosen && chosen["id"]
  end

  defp persist_tracks(album, media) do
    rows = extract_track_rows(media)

    if rows == [] do
      album
    else
      {:ok, updated_album} = Repo.transaction(fn -> upsert_tracks_and_count(album, rows) end)
      updated_album
    end
  end

  defp extract_track_rows(media) do
    media
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {medium, disc_idx} ->
      disc_number = parse_positive_int(medium["position"], disc_idx)
      Enum.map(medium["tracks"] || [], &build_track_row(&1, disc_number))
    end)
    |> Enum.with_index(1)
  end

  defp build_track_row(track, disc_number) do
    %{
      disc_number: disc_number,
      title: track["title"] || get_in(track, ["recording", "title"]) || "Sem título",
      length_ms: track["length"] || get_in(track, ["recording", "length"]),
      mbid: get_in(track, ["recording", "id"]) || track["id"]
    }
  end

  defp upsert_tracks_and_count(album, rows) do
    taken_mbids = fetch_taken_mbids(album.id, rows)
    Enum.each(rows, &upsert_track(album.id, &1, taken_mbids))
    count = length(rows)

    Repo.delete_all(from(t in Track, where: t.album_id == ^album.id and t.position > ^count))

    album
    |> Ecto.Changeset.change(tracks_count: count)
    |> Repo.update!()
  end

  defp fetch_taken_mbids(album_id, rows) do
    mbids = rows |> Enum.map(fn {row, _pos} -> row.mbid end) |> Enum.reject(&is_nil/1)

    if mbids == [] do
      MapSet.new()
    else
      Repo.all(
        from(t in Track,
          where: t.mbid in ^mbids and t.album_id != ^album_id,
          select: t.mbid
        )
      )
      |> MapSet.new()
    end
  end

  defp upsert_track(album_id, {row, position}, taken_mbids) do
    safe_mbid = if row.mbid && !MapSet.member?(taken_mbids, row.mbid), do: row.mbid, else: nil

    attrs = [
      album_id: album_id,
      position: position,
      disc_number: row.disc_number,
      title: row.title,
      length_ms: row.length_ms,
      mbid: safe_mbid
    ]

    Repo.insert!(struct(Track, attrs),
      on_conflict: {:replace, [:disc_number, :title, :length_ms, :mbid, :updated_at]},
      conflict_target: [:album_id, :position]
    )
  end

  defp parse_positive_int(value, _default) when is_integer(value) and value > 0, do: value
  defp parse_positive_int(_value, default), do: default

  defp pick_genre([_ | _] = genres) do
    genres |> Enum.max_by(&(&1["count"] || 0)) |> Map.get("name") |> String.capitalize()
  end

  defp pick_genre(_), do: nil

  defp artist_name(group) do
    artist_data = List.first(group["artist-credit"] || []) || %{}
    artist_data["name"] || get_in(artist_data, ["artist", "name"]) || "Artista desconhecido"
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)

  # Capa do Cover Art Archive; se ele não tem (404), a da Deezer ou nil. Se ele estiver fora,
  # mantém a URL dele.
  defp cover_url(group) do
    case Jukeboxd.MusicBrainz.client().cover_exists?(group["id"]) do
      {:ok, false} -> Jukeboxd.Deezer.cover_url(group["title"], artist_name(group))
      _ -> cover_link(group["id"])
    end
  end

  defp cover_link(mbid), do: "https://coverartarchive.org/release-group/#{mbid}/front-500"

  defp parse_year(year) do
    case Integer.parse(year) do
      {value, _} -> value
      :error -> nil
    end
  end
end

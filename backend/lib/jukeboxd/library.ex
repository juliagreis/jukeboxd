defmodule Jukeboxd.Library do
  @moduledoc "Biblioteca pessoal do usuário: favoritos e diário de escuta."

  import Ecto.Query, warn: false

  alias Ecto.Multi
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.{Catalog, Repo, Reviews, Social}
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Library.{DiaryEntry, Favorite}
  alias Jukeboxd.Reviews.{Rating, Review}

  ## Favoritos

  def favorited?(user_id, album_id) do
    Repo.exists?(from(f in Favorite, where: f.user_id == ^user_id and f.album_id == ^album_id))
  end

  def track_favorited?(user_id, track_id),
    do:
      Repo.exists?(from(f in Favorite, where: f.user_id == ^user_id and f.track_id == ^track_id))

  def add_track_favorite(%User{} = user, track_id) do
    with {:ok, track} <- Catalog.fetch_track(track_id) do
      Repo.transaction(fn -> insert_track_favorite(user, track) end)
    end
  end

  defp insert_track_favorite(user, track) do
    already? = track_favorited?(user.id, track.id)

    Repo.insert!(%Favorite{user_id: user.id, track_id: track.id},
      on_conflict: :nothing,
      conflict_target: {:unsafe_fragment, "(user_id, track_id) WHERE track_id IS NOT NULL"}
    )

    unless already?,
      do: Social.record(user, :favorited, :track, track.id, track_activity_metadata(track))

    track
  end

  def remove_track_favorite(%User{} = user, track_id) do
    with {:ok, track} <- Catalog.fetch_track(track_id) do
      Repo.transaction(fn ->
        Repo.delete_all(
          from(f in Favorite, where: f.user_id == ^user.id and f.track_id == ^track.id)
        )

        Social.unrecord(user, :favorited, :track, track.id)
      end)
      |> case do
        {:ok, _} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end
  end

  @doc "Idempotente: favoritar duas vezes não gera erro, duplicata nem atividade repetida."
  def add_favorite(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      Repo.transaction(fn -> insert_album_favorite(user, album) end)
    end
  end

  defp insert_album_favorite(user, album) do
    already? = favorited?(user.id, album.id)

    Repo.insert!(%Favorite{user_id: user.id, album_id: album.id},
      on_conflict: :nothing,
      conflict_target: {:unsafe_fragment, "(user_id, album_id) WHERE album_id IS NOT NULL"}
    )

    unless already?,
      do: Social.record(user, :favorited, :album, album.id, Social.album_meta(album))

    album
  end

  def remove_favorite(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      {:ok, _} =
        Repo.transaction(fn ->
          Repo.delete_all(
            from(f in Favorite, where: f.user_id == ^user.id and f.album_id == ^album.id)
          )

          Social.unrecord(user, :favorited, :album, album.id)
        end)

      :ok
    end
  end

  def list_favorites(user_id) do
    Repo.all(
      from(a in Album,
        join: f in Favorite,
        on: f.album_id == a.id,
        join: ar in assoc(a, :artist),
        where: f.user_id == ^user_id,
        order_by: [desc: f.inserted_at],
        preload: [artist: ar]
      )
    )
  end

  ## Diário de escuta

  @doc """
  Registra uma escuta. O mesmo álbum pode ser registrado várias vezes (reescuta). Com `rating`,
  grava também a nota do álbum, na mesma transação: se uma falhar, nenhuma fica.
  """
  def log_entry(user, album_id, attrs, rating \\ nil)

  def log_entry(%User{} = user, album_id, attrs, nil), do: insert_entry(user, album_id, attrs)

  def log_entry(%User{} = user, album_id, attrs, rating) do
    Repo.transaction(fn ->
      with {:ok, _} <- Reviews.rate_album(user, album_id, rating),
           {:ok, entry} <- insert_entry(user, album_id, attrs) do
        entry
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  defp insert_entry(user, album_id, attrs) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      changeset = DiaryEntry.changeset(%DiaryEntry{user_id: user.id, album_id: album.id}, attrs)

      Multi.new()
      |> Multi.insert(:entry, changeset)
      |> Multi.run(:activity, fn _repo, %{entry: entry} ->
        meta =
          album
          |> Social.album_meta()
          |> Map.merge(%{listenedOn: Date.to_iso8601(entry.listened_on), note: entry.note})

        Repo.insert(%Jukeboxd.Social.Activity{
          actor_id: user.id,
          verb: "logged",
          target_type: "diary_entry",
          target_id: entry.id,
          metadata: meta
        })
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{entry: entry}} -> {:ok, get_diary_entry!(entry.id)}
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  def log_track_entry(%User{} = user, track_id, attrs) do
    with {:ok, track} <- Catalog.fetch_track(track_id) do
      changeset = DiaryEntry.changeset(%DiaryEntry{user_id: user.id, track_id: track.id}, attrs)

      Multi.new()
      |> Multi.insert(:entry, changeset)
      |> Multi.run(:activity, fn _repo, %{entry: entry} ->
        metadata =
          Map.put(track_activity_metadata(track), :listenedOn, Date.to_iso8601(entry.listened_on))

        Social.record(user, :logged, :diary_entry, entry.id, metadata)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{entry: entry}} -> {:ok, track_diary_entry(entry, track)}
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  def delete_entry(%User{id: user_id} = user, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %DiaryEntry{user_id: ^user_id} = entry <- Repo.get(DiaryEntry, uuid),
         {:ok, _} <-
           Repo.transaction(fn ->
             Repo.delete!(entry)
             Social.unrecord(user, :logged, :diary_entry, entry.id)
           end) do
      :ok
    else
      _ -> {:error, :not_found}
    end
  end

  def list_diary(user_id, limit \\ 100) do
    diary_query()
    |> where([e], e.user_id == ^user_id)
    |> order_by([e], desc: e.listened_on, desc: e.inserted_at)
    |> limit(^limit)
    |> Repo.all()
  end

  def list_track_diary(user_id, limit \\ 100) do
    Repo.all(
      from(e in DiaryEntry,
        join: t in assoc(e, :track),
        join: a in assoc(t, :album),
        join: ar in assoc(a, :artist),
        where: e.user_id == ^user_id,
        order_by: [desc: e.listened_on, desc: e.inserted_at],
        limit: ^limit,
        select: %{entry: e, track: t, album: a, artist: ar}
      )
    )
  end

  defp get_diary_entry!(id), do: diary_query() |> where([e], e.id == ^id) |> Repo.one!()

  defp diary_query do
    from(e in DiaryEntry,
      join: a in Album,
      on: a.id == e.album_id,
      join: ar in assoc(a, :artist),
      left_join: rt in Rating,
      on: rt.user_id == e.user_id and rt.album_id == e.album_id,
      select: %{entry: e, album: a, artist: ar, rating: rt.value}
    )
  end

  defp track_diary_entry(entry, track) do
    %{entry: entry, track: track, album: track.album, artist: track.album.artist, rating: nil}
  end

  defp track_activity_metadata(track) do
    %{
      trackId: track.id,
      title: track.title,
      albumId: track.album.id,
      albumTitle: track.album.title,
      artist: track.album.artist.name
    }
  end

  ## Contadores do perfil

  def counts(user_id) do
    %{
      diary: Repo.aggregate(from(d in DiaryEntry, where: d.user_id == ^user_id), :count),
      reviews: Repo.aggregate(from(r in Review, where: r.user_id == ^user_id), :count),
      favorites: Repo.aggregate(from(f in Favorite, where: f.user_id == ^user_id), :count)
    }
  end

  def stats(user_id, year) do
    from_date = Date.new!(year, 1, 1)
    to_date = Date.new!(year + 1, 1, 1)
    rating_start = DateTime.new!(from_date, ~T[00:00:00], "Etc/UTC")
    rating_end = DateTime.new!(to_date, ~T[00:00:00], "Etc/UTC")

    entries =
      from(d in subquery(listens(user_id, from_date, to_date)))

    monthly = monthly_listens(entries)
    rating_avg = stats_rating_avg(user_id, rating_start, rating_end)

    %{
      year: year,
      listens: Repo.aggregate(entries, :count),
      albums:
        Repo.one(from(d in entries, select: fragment("count(DISTINCT ?)", d.album_id))) || 0,
      artists: stats_distinct_artists(user_id, from_date, to_date),
      averageRating: if(rating_avg, do: Float.round(rating_avg / 2, 2), else: 0.0),
      listensByMonth: for(month <- 1..12, do: %{month: month, count: Map.get(monthly, month, 0)}),
      topAlbums: stats_top_albums(user_id, from_date, to_date),
      topArtists: stats_top_artists(user_id, from_date, to_date),
      topGenres: stats_top_genres(user_id, from_date, to_date),
      topRated: stats_top_rated(user_id, rating_start, rating_end)
    }
  end

  # Escutas do ano: o diário mais as notas de álbuns que não estão no diário, no dia da nota,
  # para quem só avalia (sem registrar escuta) também ter retrospectiva.
  defp listens(user_id, from_date, to_date) do
    in_diary =
      from(d in DiaryEntry,
        where: d.user_id == ^user_id and not is_nil(d.album_id),
        select: d.album_id
      )

    rated =
      from(r in Rating,
        where:
          r.user_id == ^user_id and r.album_id not in subquery(in_diary) and
            fragment("?::date", r.inserted_at) >= ^from_date and
            fragment("?::date", r.inserted_at) < ^to_date,
        select: %{
          id: r.id,
          album_id: r.album_id,
          listened_on: type(fragment("?::date", r.inserted_at), :date)
        }
      )

    from(d in DiaryEntry,
      where: d.user_id == ^user_id and d.listened_on >= ^from_date and d.listened_on < ^to_date,
      select: %{id: d.id, album_id: d.album_id, listened_on: d.listened_on},
      union_all: ^rated
    )
  end

  defp monthly_listens(entries) do
    Repo.all(
      from(d in entries,
        group_by: fragment("date_part('month', ?)", d.listened_on),
        select: {fragment("date_part('month', ?)", d.listened_on), count(d.id)}
      )
    )
    |> Map.new(fn {month, count} -> {trunc(month), count} end)
  end

  defp stats_rating_avg(user_id, rating_start, rating_end) do
    Repo.one(
      from(r in Rating,
        where:
          r.user_id == ^user_id and r.inserted_at >= ^rating_start and
            r.inserted_at < ^rating_end,
        select: type(avg(r.value), :float)
      )
    )
  end

  defp stats_distinct_artists(user_id, from_date, to_date) do
    Repo.one(
      from(d in subquery(listens(user_id, from_date, to_date)),
        join: a in Album,
        on: a.id == d.album_id,
        select: fragment("count(DISTINCT ?)", a.artist_id)
      )
    ) || 0
  end

  defp stats_top_albums(user_id, from_date, to_date) do
    Repo.all(
      from(d in subquery(listens(user_id, from_date, to_date)),
        join: a in Album,
        on: a.id == d.album_id,
        join: ar in Artist,
        on: ar.id == a.artist_id,
        group_by: [a.id, ar.id, ar.name],
        order_by: [desc: count(d.id), asc: a.title],
        limit: 5,
        select: %{
          id: a.id,
          title: a.title,
          artist: ar.name,
          artistId: ar.id,
          year: a.release_year,
          cover: a.cover_url,
          rating: a.rating_avg,
          genre: a.genre,
          listens: count(d.id)
        }
      )
    )
  end

  defp stats_top_artists(user_id, from_date, to_date) do
    Repo.all(
      from(d in subquery(listens(user_id, from_date, to_date)),
        join: a in Album,
        on: a.id == d.album_id,
        join: ar in Artist,
        on: ar.id == a.artist_id,
        group_by: [ar.id, ar.name, ar.image_url],
        order_by: [desc: count(d.id), asc: ar.name],
        limit: 5,
        select: %{
          id: ar.id,
          name: ar.name,
          image: ar.image_url,
          listens: count(d.id),
          albums: count(a.id, :distinct)
        }
      )
    )
  end

  defp stats_top_genres(user_id, from_date, to_date) do
    genre_counts =
      Repo.all(
        from(d in subquery(listens(user_id, from_date, to_date)),
          join: a in Album,
          on: a.id == d.album_id,
          where: not is_nil(a.genre),
          group_by: a.genre,
          order_by: [desc: count(d.id)],
          select: %{name: a.genre, listens: count(d.id)}
        )
      )

    genre_total = Enum.reduce(genre_counts, 0, &(&1.listens + &2))

    genre_counts
    |> Enum.take(6)
    |> Enum.map(
      &Map.put(
        &1,
        :pct,
        if(genre_total > 0, do: round(&1.listens * 100 / genre_total), else: 0)
      )
    )
  end

  defp stats_top_rated(user_id, rating_start, rating_end) do
    Repo.all(
      from(r in Rating,
        join: a in Album,
        on: a.id == r.album_id,
        join: ar in Artist,
        on: ar.id == a.artist_id,
        where:
          r.user_id == ^user_id and r.inserted_at >= ^rating_start and
            r.inserted_at < ^rating_end,
        order_by: [desc: r.value, asc: a.title],
        limit: 5,
        select: %{
          id: a.id,
          title: a.title,
          artist: ar.name,
          artistId: ar.id,
          year: a.release_year,
          cover: a.cover_url,
          rating: r.value / 2.0,
          genre: a.genre
        }
      )
    )
  end

  def stats_years(user_id) do
    diary_years =
      from(d in DiaryEntry,
        where: d.user_id == ^user_id,
        distinct: true,
        select: fragment("date_part('year', ?)::int", d.listened_on)
      )

    rating_years =
      from(r in Rating,
        where: r.user_id == ^user_id,
        distinct: true,
        select: fragment("date_part('year', ?)::int", r.inserted_at)
      )

    years = Repo.all(union(diary_years, ^rating_years)) |> Enum.sort(:desc)
    Enum.uniq([Date.utc_today().year | years])
  end

  @showcase_labels %{
    "latest_rated" => "último avaliado",
    "top_rated" => "melhor avaliado",
    "current_album" => "álbum do momento",
    "favorite" => "favorito",
    "most_listened" => "mais ouvido"
  }

  @doc "Disco em destaque no perfil: `{modo, rótulo, album | nil}`; modo inválido vira \"latest_rated\"."
  def showcase_album(user_id, mode) do
    mode = if Map.has_key?(@showcase_labels, mode), do: mode, else: "latest_rated"
    {mode, @showcase_labels[mode], fetch_showcase_album(user_id, mode)}
  end

  defp fetch_showcase_album(user_id, "latest_rated") do
    Repo.one(
      from(r in Rating,
        join: a in Album,
        on: a.id == r.album_id,
        join: ar in assoc(a, :artist),
        where: r.user_id == ^user_id and not is_nil(r.album_id),
        order_by: [desc: r.updated_at],
        limit: 1,
        select: %{a | artist: ar}
      )
    )
  end

  defp fetch_showcase_album(user_id, "top_rated") do
    Repo.one(
      from(r in Rating,
        join: a in Album,
        on: a.id == r.album_id,
        join: ar in assoc(a, :artist),
        where: r.user_id == ^user_id and not is_nil(r.album_id),
        order_by: [desc: r.value, desc: r.updated_at],
        limit: 1,
        select: %{a | artist: ar}
      )
    )
  end

  defp fetch_showcase_album(user_id, "current_album") do
    Repo.one(
      from(d in DiaryEntry,
        join: a in Album,
        on: a.id == d.album_id,
        join: ar in assoc(a, :artist),
        where: d.user_id == ^user_id and not is_nil(d.album_id),
        order_by: [desc: d.listened_on, desc: d.inserted_at],
        limit: 1,
        select: %{a | artist: ar}
      )
    )
  end

  defp fetch_showcase_album(user_id, "favorite") do
    Repo.one(
      from(f in Favorite,
        join: a in Album,
        on: a.id == f.album_id,
        join: ar in assoc(a, :artist),
        where: f.user_id == ^user_id and not is_nil(f.album_id),
        order_by: [desc: f.inserted_at],
        limit: 1,
        select: %{a | artist: ar}
      )
    )
  end

  defp fetch_showcase_album(user_id, "most_listened") do
    album_id =
      Repo.one(
        from(d in DiaryEntry,
          where: d.user_id == ^user_id and not is_nil(d.album_id),
          group_by: d.album_id,
          order_by: [desc: count(d.id), desc: max(d.listened_on)],
          limit: 1,
          select: d.album_id
        )
      )

    if album_id do
      Repo.one(
        from(a in Album,
          join: ar in assoc(a, :artist),
          where: a.id == ^album_id,
          select: %{a | artist: ar}
        )
      )
    end
  end

  @doc "Vitrine de álbuns avaliados por um usuário com ordenação, filtros e paginação."
  def list_user_ratings(user_id, params \\ %{}) do
    {limit, offset} = Jukeboxd.Pagination.limit_offset(params, 24)
    base = user_ratings_query(user_id, params)
    total = Repo.aggregate(base, :count)

    rows =
      base
      |> order_user_ratings(params["sort"])
      |> limit(^(limit + 1))
      |> offset(^offset)
      |> select([r, a, ar], %{
        album: %{a | artist: ar},
        rating: r.value / 2.0,
        rated_at: r.updated_at
      })
      |> Repo.all()

    {page_rows, rest} = Enum.split(rows, limit)
    album_ids = Enum.map(page_rows, & &1.album.id)
    favorited_ids = user_favorited_album_ids(user_id, album_ids)
    reviewed_ids = user_reviewed_album_ids(user_id, album_ids)

    items =
      Enum.map(page_rows, fn row ->
        Map.merge(row, %{
          favorited: MapSet.member?(favorited_ids, row.album.id),
          reviewed: MapSet.member?(reviewed_ids, row.album.id)
        })
      end)

    %{items: items, total: total, has_more: rest != [], genres: user_rated_genres(user_id)}
  end

  defp user_ratings_query(user_id, params) do
    from(r in Rating,
      join: a in Album,
      on: a.id == r.album_id,
      join: ar in assoc(a, :artist),
      where: r.user_id == ^user_id and not is_nil(r.album_id)
    )
    |> filter_ratings_genre(params["genre"])
    |> filter_ratings_min(params["minRating"])
  end

  defp filter_ratings_genre(query, genre) when is_binary(genre) do
    trimmed = String.trim(genre)

    if trimmed == "",
      do: query,
      else: where(query, [_r, a, _ar], ilike(a.genre, ^trimmed))
  end

  defp filter_ratings_genre(query, _), do: query

  defp filter_ratings_min(query, min_rating) when is_binary(min_rating) do
    case Float.parse(String.trim(min_rating)) do
      {num, ""} when num > 0 ->
        min_val = round(num * 2)
        where(query, [r, _a, _ar], r.value >= ^min_val)

      _ ->
        query
    end
  end

  defp filter_ratings_min(query, _), do: query

  defp order_user_ratings(query, "rating_desc"),
    do: order_by(query, [r, a, _ar], desc: r.value, desc: r.updated_at, asc: a.title)

  defp order_user_ratings(query, "rating_asc"),
    do: order_by(query, [r, a, _ar], asc: r.value, desc: r.updated_at, asc: a.title)

  defp order_user_ratings(query, "title"),
    do: order_by(query, [_r, a, _ar], asc: a.title)

  defp order_user_ratings(query, "year"),
    do: order_by(query, [_r, a, _ar], desc_nulls_last: a.release_year, asc: a.title)

  defp order_user_ratings(query, _),
    do: order_by(query, [r, a, _ar], desc: r.updated_at, asc: a.title)

  defp user_rated_genres(user_id) do
    Repo.all(
      from(r in Rating,
        join: a in Album,
        on: a.id == r.album_id,
        where: r.user_id == ^user_id and not is_nil(r.album_id) and not is_nil(a.genre),
        distinct: true,
        order_by: [asc: a.genre],
        select: a.genre
      )
    )
  end

  defp user_favorited_album_ids(_user_id, []), do: MapSet.new()

  defp user_favorited_album_ids(user_id, album_ids) do
    Repo.all(
      from(f in Favorite,
        where: f.user_id == ^user_id and f.album_id in ^album_ids,
        select: f.album_id
      )
    )
    |> MapSet.new()
  end

  defp user_reviewed_album_ids(_user_id, []), do: MapSet.new()

  defp user_reviewed_album_ids(user_id, album_ids) do
    Repo.all(
      from(rv in Review,
        where: rv.user_id == ^user_id and rv.album_id in ^album_ids and is_nil(rv.deleted_at),
        select: rv.album_id
      )
    )
    |> MapSet.new()
  end
end

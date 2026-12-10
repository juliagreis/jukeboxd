defmodule Jukeboxd.Catalog do
  @moduledoc """
  Contexto do catálogo musical (artistas, álbuns, faixas).

  O catálogo é populado por `priv/repo/seeds.exs` e pode sincronizar resultados
  do MusicBrainz sob demanda por meio de `Jukeboxd.Catalog.Sync`.
  """

  import Ecto.Query, warn: false
  require Logger

  alias Jukeboxd.Repo
  alias Jukeboxd.Pagination
  alias Jukeboxd.Catalog.{Album, Artist, Track}
  alias Jukeboxd.Catalog.Sync
  alias Jukeboxd.Library.{DiaryEntry, Favorite}
  alias Jukeboxd.Reviews.Rating

  ## Álbuns

  def fetch_album(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Album{} = album <- Repo.get(Album, uuid) do
      {:ok, Repo.preload(album, :artist)}
    else
      _ -> {:error, :not_found}
    end
  end

  def fetch_track(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Track{} = track <- Repo.get(Track, uuid) do
      {:ok, Repo.preload(track, album: :artist)}
    else
      _ -> {:error, :not_found}
    end
  end

  @doc """
  Recomendações a partir dos álbuns que a pessoa avaliou bem (4 estrelas ou mais; sem nenhum,
  3 ou mais; sem notas, o que está no diário). Junta, nesta ordem e sem repetir:
  1. o que quem também curtiu esses álbuns avaliou bem;
  2. outros álbuns dos mesmos artistas;
  3. álbuns dos mesmos gêneros.
  Completa com os populares. Só álbuns com capa e que a pessoa ainda não avaliou, ouviu ou
  favoritou. Devolve `[{album, motivo}]`.
  """
  def recommendations(user_id, limit \\ 6) do
    seen = seen_album_ids(user_id)
    liked = liked_albums(user_id)

    # as duas primeiras fontes entram com até metade da lista cada; o gênero completa
    half = max(div(limit, 2), 1)

    picks =
      [
        {&by_similar_users(&1, user_id, liked), half},
        {&by_artist(&1, liked), half},
        {&by_genre(&1, liked), limit}
      ]
      |> Enum.reduce([], fn {source, cap}, acc ->
        room = min(cap, limit - length(acc))
        taken = seen ++ Enum.map(acc, fn {album, _} -> album.id end)
        if room > 0, do: acc ++ source.({taken, room}), else: acc
      end)

    if length(picks) >= limit do
      picks
    else
      taken = seen ++ Enum.map(picks, fn {album, _} -> album.id end)

      popular =
        with_cover()
        |> where([album: a], a.id not in ^taken)
        |> order_by([album: a], desc: a.ratings_count, desc_nulls_last: a.rating_avg)
        |> limit(^(limit - length(picks)))
        |> Repo.all()
        |> Enum.map(&{&1, "Popular no Jukeboxd"})

      picks ++ popular
    end
  end

  # notas vão de 1 a 10 (meia estrela); 8 = 4 estrelas
  defp liked_albums(user_id) do
    rated = fn min ->
      Repo.all(
        from(r in Rating,
          join: a in Album,
          on: a.id == r.album_id,
          join: ar in assoc(a, :artist),
          where: r.user_id == ^user_id and r.value >= ^min,
          order_by: [desc: r.value, desc: r.updated_at],
          limit: 20,
          select: %{
            id: a.id,
            title: a.title,
            genre: a.genre,
            artist_id: a.artist_id,
            artist: ar.name
          }
        )
      )
    end

    case rated.(8) do
      [] ->
        case rated.(6) do
          [] ->
            Repo.all(
              from(d in DiaryEntry,
                join: a in Album,
                on: a.id == d.album_id,
                join: ar in assoc(a, :artist),
                where: d.user_id == ^user_id,
                order_by: [desc: d.listened_on],
                limit: 20,
                distinct: a.id,
                select: %{
                  id: a.id,
                  title: a.title,
                  genre: a.genre,
                  artist_id: a.artist_id,
                  artist: ar.name
                }
              )
            )

          some ->
            some
        end

      best ->
        best
    end
  end

  defp seen_album_ids(user_id) do
    by_album = fn schema ->
      from(x in schema,
        where: x.user_id == ^user_id and not is_nil(x.album_id),
        select: x.album_id
      )
    end

    by_track = fn schema ->
      from(x in schema,
        join: t in assoc(x, :track),
        where: x.user_id == ^user_id,
        select: t.album_id
      )
    end

    [
      by_album.(Rating),
      by_album.(DiaryEntry),
      by_album.(Favorite),
      by_track.(DiaryEntry),
      by_track.(Favorite)
    ]
    |> Enum.flat_map(&Repo.all/1)
    |> Enum.uniq()
  end

  defp with_cover do
    base_albums()
    |> where([album: a], not is_nil(a.cover_url) and not like(a.cover_url, "%placeholder%"))
  end

  defp by_similar_users(_, _user_id, []), do: []

  defp by_similar_users({taken, limit}, user_id, liked) do
    liked_ids = Enum.map(liked, & &1.id)
    titles = Map.new(liked, &{&1.id, &1.title})

    # quem deu 4+ estrelas para algum dos mesmos álbuns, e qual desses álbuns em comum
    peers =
      Repo.all(
        from(r in Rating,
          where: r.album_id in ^liked_ids and r.user_id != ^user_id and r.value >= 8,
          select: {r.user_id, r.album_id}
        )
      )
      |> Map.new()

    if peers == %{} do
      []
    else
      Repo.all(
        from(r in Rating,
          where: r.user_id in ^Map.keys(peers) and r.value >= 8 and r.album_id not in ^taken,
          group_by: r.album_id,
          order_by: [desc: count(r.id), desc: avg(r.value)],
          limit: ^limit,
          select: {r.album_id, type(fragment("(array_agg(?))[1]", r.user_id), Ecto.UUID)}
        )
      )
      |> then(fn rows ->
        albums =
          with_cover()
          |> where([album: a], a.id in ^Enum.map(rows, &elem(&1, 0)))
          |> Repo.all()
          |> Map.new(&{&1.id, &1})

        for {album_id, peer} <- rows, album = albums[album_id] do
          {album, "Quem curtiu #{titles[peers[peer]]} também curtiu"}
        end
      end)
    end
  end

  defp by_artist({taken, limit}, liked) do
    names = Map.new(liked, &{&1.artist_id, &1.artist})

    with_cover()
    |> where([album: a], a.artist_id in ^Map.keys(names) and a.id not in ^taken)
    |> order_by([album: a], desc_nulls_last: a.rating_avg, desc_nulls_last: a.release_year)
    |> limit(^limit)
    |> Repo.all()
    |> Enum.map(&{&1, "Mais de #{names[&1.artist_id]}"})
  end

  defp by_genre({taken, limit}, liked) do
    by_genre = liked |> Enum.reject(&is_nil(&1.genre)) |> Enum.group_by(& &1.genre)

    if by_genre == %{} do
      []
    else
      with_cover()
      |> where([album: a], a.genre in ^Map.keys(by_genre) and a.id not in ^taken)
      |> order_by([album: a], desc_nulls_last: a.rating_avg, desc: a.ratings_count)
      |> limit(^limit)
      |> Repo.all()
      |> Enum.map(&{&1, "Porque você curtiu #{hd(by_genre[&1.genre]).title}"})
    end
  end

  @doc """
  Lista álbuns. Parâmetros aceitos (todos opcionais, vindos da query string):
  `q` (título ou artista), `genre`, `year` (inteiro; inválido é ignorado), `artist_id`, `sort` (rating | year | popular | title),
  `limit` e `page`.
  """
  def list_albums(params \\ %{}) do
    {limit, offset} = Pagination.limit_offset(params)

    base_albums()
    |> filter_q(params["q"])
    |> filter_genre(params["genre"])
    |> filter_year(params["year"])
    |> filter_artist(params["artist_id"])
    |> filter_covered_unique(params["covered"])
    |> sort(params["sort"], params["q"])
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

  def search_tracks(query, limit \\ 30, page \\ 1, sort \\ "relevance") do
    words = words(query || "")
    {limit, offset} = Pagination.limit_offset(%{"limit" => limit, "page" => page})

    ordering =
      case sort do
        "duration" -> [desc: :length_ms, asc: :title]
        _ -> [asc: :title, asc: :position]
      end

    Repo.all(
      from(t in Track,
        join: a in assoc(t, :album),
        join: ar in assoc(a, :artist),
        where: ^tracks_words(words),
        order_by: ^ordering,
        limit: ^limit,
        offset: ^offset,
        select: {t, a, ar}
      )
    )
  end

  @doc "Outros álbuns do mesmo artista e álbuns do mesmo gênero (barra lateral da página do álbum)."
  def related_albums(%Album{} = album, limit \\ 6) do
    more_from_artist =
      base_albums()
      |> where([album: a], a.artist_id == ^album.artist_id and a.id != ^album.id)
      |> order_by([album: a], desc_nulls_last: a.release_year)
      |> limit(^limit)
      |> Repo.all()

    same_genre =
      case album.genre do
        nil ->
          []

        genre ->
          base_albums()
          |> where([album: a], a.genre == ^genre and a.artist_id != ^album.artist_id)
          |> order_by([album: a], desc_nulls_last: a.rating_avg)
          |> limit(^limit)
          |> Repo.all()
      end

    %{more_from_artist: more_from_artist, same_genre: same_genre}
  end

  ## Artistas

  def list_artists(params \\ %{}) do
    {limit, offset} = Pagination.limit_offset(params)

    ordering =
      case params["sort"] do
        "recent" -> [desc: :inserted_at, asc: :name]
        _ -> [asc: :name]
      end

    Artist
    |> filter_artist_name(params["q"])
    |> order_by(^ordering)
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
    |> order_by([album: a], desc_nulls_last: a.release_year)
    |> Repo.all()
  end

  @doc "Busca só no banco local, sem tocar no MusicBrainz."
  def search(params) do
    query = String.trim(params["q"] || "")

    %{
      albums: list_albums(params),
      artists: list_artists(%{"q" => query, "limit" => params["limit"] || "20"})
    }
  end

  @doc """
  Garante a importação do termo no MusicBrainz em segundo plano (no máximo uma vez a cada 24h por
  termo normalizado e nunca duas em paralelo). Devolve `true` enquanto a importação está rodando.
  """
  def import_remote_search(query) do
    key = {:music_brainz_search, normalize_term(query)}

    # o marcador expira sozinho se a tarefa morrer sem gravar o resultado
    case Cachex.fetch(:jukeboxd_cache, key, fn _ ->
           {:commit, :running, expire: :timer.minutes(3)}
         end) do
      {:commit, :running} ->
        Task.Supervisor.start_child(Jukeboxd.TaskSupervisor, fn ->
          run_remote_import(key, query)
        end)

        true

      {:ok, :running} ->
        true

      _ ->
        false
    end
  end

  defp run_remote_import(key, query) do
    ttl =
      try do
        case remote_search(query, 100) do
          {:ok, _} -> :timer.hours(24)
          :error -> :timer.minutes(5)
        end
      rescue
        e ->
          Logger.warning("importação MusicBrainz falhou: #{Exception.message(e)}")
          :timer.minutes(5)
      catch
        kind, reason ->
          Logger.warning("importação MusicBrainz falhou: #{inspect({kind, reason})}")
          :timer.minutes(5)
      end

    Cachex.put(:jukeboxd_cache, key, :done, expire: ttl)
  end

  defp normalize_term(query) do
    query
    |> String.trim()
    |> String.downcase()
    |> :unicode.characters_to_nfd_binary()
    |> String.replace(~r/\p{Mn}/u, "")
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

  @doc """
  Álbum sem capa (de antes da Deezer, ou que o Cover Art Archive não tem): procura na Deezer e
  grava. Uma tentativa por álbum por dia; precisa do artista carregado.
  """
  def ensure_cover(%Album{cover_url: nil, artist: %Artist{name: artist}} = album) do
    # fetch só grava (:commit) na primeira tentativa do dia; as seguintes voltam :ok
    with {:commit, _} <-
           Cachex.fetch(:jukeboxd_cache, {:cover_try, album.id}, fn _ ->
             {:commit, true, expire: :timer.hours(24)}
           end),
         url when is_binary(url) <- Jukeboxd.Deezer.cover_url(album.title, artist) do
      Repo.update_all(from(a in Album, where: a.id == ^album.id and is_nil(a.cover_url)),
        set: [cover_url: url]
      )

      %{album | cover_url: url}
    else
      _ -> album
    end
  end

  def ensure_cover(album), do: album

  @doc """
  Capa da Deezer para o álbum do `mbid` cuja capa do Cover Art Archive não carregou no navegador.
  Achando, troca a capa gravada; devolve a URL ou `nil`.
  """
  def deezer_cover_for(mbid) do
    with %Album{} = album <- Repo.get_by(Album, mbid: mbid) |> Repo.preload(:artist),
         url when is_binary(url) <- Jukeboxd.Deezer.cover_url(album.title, album.artist.name) do
      Repo.update_all(from(a in Album, where: a.id == ^album.id), set: [cover_url: url])
      url
    else
      _ -> nil
    end
  end

  @doc "Mesmo que `ensure_cover/1` para uma lista, em segundo plano (a resposta não espera)."
  def ensure_covers_async(albums) do
    case Enum.filter(albums, &(is_nil(&1.cover_url) and match?(%Artist{}, &1.artist))) do
      [] ->
        :ok

      missing ->
        Task.Supervisor.start_child(Jukeboxd.TaskSupervisor, fn ->
          Enum.each(Enum.take(missing, 10), &ensure_cover/1)
        end)

        :ok
    end
  end

  # Duas consultas: o texto livre acha títulos; a por artista traz a discografia oficial,
  # que a busca livre esconde atrás de covers e tributos com o nome do artista no título.
  defp remote_search(query, limit) do
    term = String.replace(query, ["\"", "\\"], "")

    results =
      Enum.map(
        [
          query,
          ~s{artist:"#{term}" AND status:official AND (primarytype:album OR primarytype:ep)}
        ],
        &Jukeboxd.MusicBrainz.client().search_release_groups(&1, limit: limit)
      )

    if Enum.any?(results, &match?({:ok, %{"release-groups" => _}}, &1)) do
      {:ok,
       for({:ok, %{"release-groups" => groups}} <- results, group <- groups, do: group)
       |> Enum.uniq_by(& &1["id"])
       |> Enum.filter(&relevant_hit?(&1, query))
       |> Sync.upsert_search_hits()
       |> Enum.flat_map(fn
         {:ok, album} -> [album]
         _ -> []
       end)}
    else
      :error
    end
  end

  # Ao vivo, coletâneas, bootlegs etc. (tipo secundário) só entram se o título bater com a busca.
  defp relevant_hit?(group, query) do
    (group["secondary-types"] || []) == [] or
      String.contains?(String.downcase(group["title"] || ""), String.downcase(query))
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
    where(query, ^albums_words(words(q)))
  end

  defp filter_q(query, _), do: query

  defp filter_genre(query, genre) when is_binary(genre) and genre != "",
    do: where(query, [album: a], a.genre == ^genre)

  defp filter_genre(query, _), do: query

  defp filter_year(query, year) do
    case Integer.parse(to_string(year)) do
      {y, ""} -> where(query, [album: a], a.release_year == ^y)
      _ -> query
    end
  end

  defp filter_artist(query, id) when is_binary(id) and id != "" do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> where(query, [album: a], a.artist_id == ^uuid)
      :error -> where(query, [album: a], false)
    end
  end

  defp filter_artist(query, _), do: query

  # Lançamentos da home: só com capa e uma linha por título+artista (a de menor id), sem diferenciar caixa.
  defp filter_covered_unique(query, covered) when covered in ["1", "true", true] do
    where(
      query,
      [album: a, artist: ar],
      not is_nil(a.cover_url) and a.cover_url != "" and
        fragment(
          "NOT EXISTS (SELECT 1 FROM albums d JOIN artists dar ON dar.id = d.artist_id WHERE lower(trim(d.title)) = lower(trim(?)) AND lower(trim(dar.name)) = lower(trim(?)) AND d.cover_url IS NOT NULL AND d.cover_url <> '' AND d.id < ?)",
          a.title,
          ar.name,
          a.id
        )
    )
  end

  defp filter_covered_unique(query, _), do: query

  defp filter_artist_name(query, q) when is_binary(q) and q != "" do
    words = words(q)

    where(
      query,
      [ar],
      ^Enum.reduce(words, dynamic(true), fn w, acc ->
        dynamic([ar], ^acc and like(fragment("immutable_unaccent(lower(?))", ar.name), ^w))
      end)
    )
  end

  defp filter_artist_name(query, _), do: query

  # Relevância: título ou artista exatos primeiro, depois os mais avaliados e os mais antigos (discografia em ordem).
  defp sort(query, "relevance", q) when is_binary(q) and q != "" do
    q = String.trim(q)

    order_by(query, [album: a, artist: ar],
      # álbuns já avaliados no Jukeboxd vêm antes dos que só existem no MusicBrainz
      desc: a.ratings_count > 0,
      desc: fragment("lower(?) = lower(?)", a.title, ^q),
      desc: fragment("lower(?) = lower(?)", ar.name, ^q),
      asc: fragment("CASE ? WHEN 'Album' THEN 0 WHEN 'EP' THEN 1 ELSE 2 END", a.primary_type),
      desc: a.ratings_count,
      asc_nulls_last: a.release_year,
      asc: a.title
    )
  end

  defp sort(query, sort, _q), do: sort(query, sort)

  # sem termo de busca: mais avaliados primeiro, depois título
  defp sort(query, "relevance"),
    do: order_by(query, [album: a], desc: a.ratings_count, asc: a.title)

  defp sort(query, "rating"),
    do: order_by(query, [album: a], desc_nulls_last: a.rating_avg, desc: a.ratings_count)

  defp sort(query, "year"),
    do: order_by(query, [album: a], desc_nulls_last: a.release_year, asc: a.title)

  defp sort(query, "popular"), do: order_by(query, [album: a], desc: a.ratings_count)

  defp sort(query, "weekly") do
    week_start = Date.add(Date.utc_today(), -6)

    order_by(query, [album: a],
      desc:
        fragment(
          "((SELECT count(*) FROM diary_entries d WHERE d.album_id = ? AND d.listened_on >= ?) + (SELECT count(*) FROM diary_entries d JOIN tracks t ON t.id = d.track_id WHERE t.album_id = ? AND d.listened_on >= ?))",
          a.id,
          ^week_start,
          a.id,
          ^week_start
        ),
      desc_nulls_last: a.rating_avg,
      asc: a.title
    )
  end

  defp sort(query, _), do: order_by(query, [album: a], asc: a.title)

  # Cada palavra do termo precisa aparecer no título OU no artista (sem acento nem caixa), então
  # "título artista" acha o álbum. Usa as mesmas expressões dos índices trigram de immutable_unaccent.
  defp albums_words(words) do
    Enum.reduce(words, dynamic(true), fn w, acc ->
      dynamic(
        [album: a, artist: ar],
        ^acc and
          (like(fragment("immutable_unaccent(lower(?))", a.title), ^w) or
             like(fragment("immutable_unaccent(lower(?))", ar.name), ^w))
      )
    end)
  end

  defp tracks_words(words) do
    Enum.reduce(words, dynamic(true), fn w, acc ->
      dynamic(
        [t, _a, ar],
        ^acc and
          (like(fragment("immutable_unaccent(lower(?))", t.title), ^w) or
             like(fragment("immutable_unaccent(lower(?))", ar.name), ^w))
      )
    end)
  end

  defp words(term),
    do: term |> fold() |> String.split(~r/\s+/, trim: true) |> Enum.map(&like_pattern/1)

  @doc "Minúsculas e sem acento: a mesma dobra que a busca e o casamento do Spotify usam."
  def fold(text) do
    text
    |> String.normalize(:nfd)
    |> String.replace(~r/\p{Mn}/u, "")
    |> String.downcase()
  end

  # escapa %, _ e \ para que o termo digitado não vire curinga do LIKE
  defp like_pattern(term) do
    escaped = String.replace(term, ["\\", "%", "_"], fn char -> "\\" <> char end)
    "%" <> String.downcase(escaped) <> "%"
  end
end

defmodule Jukeboxd.Spotify do
  @moduledoc """
  Conexão com o Spotify (Authorization Code flow) e sugestões a partir do que a pessoa ouve.
  O cliente HTTP é um behaviour para ser trocado por Mox nos testes. Tokens nunca saem daqui.
  """
  import Ecto.Query
  import Ecto.Changeset, only: [change: 2]

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo
  alias Jukeboxd.Reviews.Rating
  alias Jukeboxd.Spotify.Connection

  @callback token(keyword()) :: {:ok, map()} | {:error, :invalid_grant | term()}
  @callback get(String.t(), String.t(), keyword()) :: {:ok, map()} | {:error, term()}

  @scopes "user-read-recently-played user-top-read user-library-read"
  @limit 12

  def client, do: Application.get_env(:jukeboxd, :spotify_client, Jukeboxd.Spotify.Client)

  @doc "`{client_id, client_secret}` das variáveis de ambiente, ou `nil` se faltar alguma."
  def credentials do
    config = Application.get_env(:jukeboxd, :spotify, [])

    case {config[:client_id], config[:client_secret]} do
      {id, secret} when is_binary(id) and id != "" and is_binary(secret) and secret != "" ->
        {id, secret}

      _ ->
        nil
    end
  end

  def available?, do: credentials() != nil

  def authorize_url(state, redirect_uri) do
    {client_id, _} = credentials()

    "https://accounts.spotify.com/authorize?" <>
      URI.encode_query(
        client_id: client_id,
        response_type: "code",
        redirect_uri: redirect_uri,
        scope: @scopes,
        state: state
      )
  end

  def get_connection(user_id), do: Repo.get_by(Connection, user_id: user_id)

  def connect(user_id, code, redirect_uri) do
    with {:ok, %{"access_token" => access, "refresh_token" => refresh} = body} <-
           client().token(
             grant_type: "authorization_code",
             code: code,
             redirect_uri: redirect_uri
           ) do
      me =
        case client().get("/me", access, []) do
          {:ok, me} -> me
          _ -> %{}
        end

      Cachex.del(:jukeboxd_cache, {:spotify, user_id})

      %Connection{user_id: user_id}
      |> change(%{
        access_token: access,
        refresh_token: refresh,
        expires_at: expires_at(body),
        spotify_user_id: me["id"],
        display_name: me["display_name"]
      })
      |> Repo.insert(
        on_conflict: {:replace_all_except, [:id, :user_id, :inserted_at]},
        conflict_target: :user_id
      )
    else
      {:ok, _body_without_refresh} -> {:error, :invalid_response}
      error -> error
    end
  end

  def disconnect(user_id) do
    Cachex.del(:jukeboxd_cache, {:spotify, user_id})
    Repo.delete_all(from(c in Connection, where: c.user_id == ^user_id))
    :ok
  end

  @doc "Access token válido, renovando pelo refresh_token se expirou. `invalid_grant` apaga a conexão."
  def access_token(%Connection{} = conn) do
    if DateTime.compare(conn.expires_at, DateTime.add(DateTime.utc_now(), 60)) == :gt do
      {:ok, conn.access_token}
    else
      case client().token(grant_type: "refresh_token", refresh_token: conn.refresh_token) do
        {:ok, %{"access_token" => access} = body} ->
          conn
          |> change(%{
            access_token: access,
            refresh_token: body["refresh_token"] || conn.refresh_token,
            expires_at: expires_at(body)
          })
          |> Repo.update!()

          {:ok, access}

        {:error, :invalid_grant} ->
          disconnect(conn.user_id)
          {:error, :not_connected}

        {:ok, _} ->
          {:error, :invalid_response}

        error ->
          error
      end
    end
  end

  @doc """
  `{:ok, %{to_rate: [...], from_top_artists: [...]}}`: `to_rate` mistura `%Album{}` do catálogo e
  mapas `%{title, artist, cover, searchQuery}` de discos que ainda não estão no catálogo.
  """
  def suggestions(user_id) do
    with %Connection{} = conn <- get_connection(user_id) || {:error, :not_connected},
         {:ok, {listened, top_artists, _tracks}} <- spotify_data(conn) do
      {:ok, match_catalog(user_id, listened, top_artists)}
    end
  end

  @recent_limit 50
  @recent_albums 20

  @doc """
  Álbuns ouvidos recentemente (até #{@recent_albums}, distintos, o mais recente primeiro), só os
  com capa. `playedAt` é a última escuta; `albumId` aparece quando o álbum existe no catálogo
  (mesma regra de casamento das sugestões).
  """
  def recent(user_id) do
    with %Connection{} = conn <- get_connection(user_id) || {:error, :not_connected},
         {:ok, {_, _, tracks}} <- spotify_data(conn) do
      names = tracks |> Enum.map(&artist_key(&1.artist)) |> Enum.uniq()

      catalog = catalog_albums(names)

      {:ok,
       tracks
       |> Enum.uniq_by(&{String.downcase(&1.albumTitle), artist_key(&1.artist)})
       |> Enum.take(@recent_albums)
       |> Enum.map(fn t ->
         album = find_album(catalog, t.albumTitle, t.artist)

         t
         |> Map.delete(:trackTitle)
         |> Map.put(:albumId, album && album.id)
         |> Map.put(:searchQuery, "#{strip_suffix(t.albumTitle)} #{t.artist}")
       end)}
    end
  end

  # Só os dados do Spotify ficam em cache (10 min por usuário); o cruzamento com o catálogo e as
  # notas é refeito a cada pedido, então um disco avaliado some da lista na hora.
  defp spotify_data(conn) do
    case Cachex.fetch(:jukeboxd_cache, {:spotify, conn.user_id}, fn _ ->
           case fetch_spotify(conn) do
             {:ok, data} -> {:commit, data, expire: :timer.minutes(10)}
             error -> {:ignore, error}
           end
         end) do
      {status, data} when status in [:ok, :commit] and is_tuple(data) -> {:ok, data}
      {:ignore, error} -> error
      {:error, _} = error -> error
    end
  end

  defp fetch_spotify(conn) do
    # as 4 chamadas são independentes: em paralelo, o total é o da mais lenta (e não a soma)
    with {:ok, token} <- access_token(conn),
         {:ok, [recent, top, saved, artists]} <-
           parallel_get(token, [
             {"/me/player/recently-played", limit: 50},
             {"/me/top/tracks", time_range: "medium_term", limit: 50},
             {"/me/albums", limit: 20},
             {"/me/top/artists", time_range: "medium_term", limit: 20}
           ]) do
      tracks =
        (recent["items"] || [])
        |> Enum.map(&recent_track/1)
        |> Enum.reject(&is_nil/1)
        |> Enum.take(@recent_limit)

      listened =
        Enum.map(recent["items"] || [], &get_in(&1, ["track", "album"])) ++
          Enum.map(top["items"] || [], & &1["album"]) ++
          Enum.map(saved["items"] || [], & &1["album"])

      {:ok,
       {listened |> Enum.map(&spotify_album/1) |> Enum.reject(&is_nil/1),
        Enum.map(artists["items"] || [], & &1["name"]), tracks}}
    end
  end

  defp parallel_get(token, calls) do
    calls
    |> Task.async_stream(fn {path, opts} -> client().get(path, token, opts) end,
      max_concurrency: length(calls),
      timeout: 8_000,
      on_timeout: :kill_task,
      ordered: true
    )
    |> Enum.reduce_while({:ok, []}, fn
      {:ok, {:ok, body}}, {:ok, acc} -> {:cont, {:ok, [body | acc]}}
      {:ok, {:error, _} = error}, _ -> {:halt, error}
      {:exit, reason}, _ -> {:halt, {:error, reason}}
    end)
    |> case do
      {:ok, bodies} -> {:ok, Enum.reverse(bodies)}
      error -> error
    end
  end

  defp recent_track(%{"track" => %{"name" => name, "album" => %{"name" => album} = a} = t} = item) do
    artist = get_in(t, ["artists", Access.at(0), "name"])
    cover = get_in(a, ["images", Access.at(0), "url"])

    if is_binary(name) and is_binary(album) and is_binary(artist) and is_binary(cover) do
      %{
        trackTitle: name,
        artist: artist,
        albumTitle: album,
        cover: cover,
        playedAt: item["played_at"]
      }
    end
  end

  defp recent_track(_), do: nil

  # singles ficam de fora: a ideia é sugerir discos
  defp spotify_album(%{"name" => title, "artists" => [%{"name" => artist} | _]} = album)
       when is_binary(title) and is_binary(artist) do
    if album["album_type"] != "single" do
      %{title: title, artist: artist, cover: get_in(album, ["images", Access.at(0), "url"])}
    end
  end

  defp spotify_album(_), do: nil

  defp match_catalog(user_id, listened, top_artists) do
    listened = Enum.uniq_by(listened, &{normalize(&1.title), artist_key(&1.artist)})
    top_keys = top_artists |> Enum.filter(&is_binary/1) |> Enum.map(&artist_key/1)
    names = Enum.uniq(Enum.map(listened, &artist_key(&1.artist)) ++ top_keys)

    catalog = catalog_albums(names)

    rated =
      MapSet.new(
        Repo.all(
          from(r in Rating,
            where: r.user_id == ^user_id and not is_nil(r.album_id),
            select: r.album_id
          )
        )
      )

    to_rate =
      listened
      |> Enum.map(fn s ->
        find_album(catalog, s.title, s.artist) ||
          Map.put(s, :searchQuery, "#{strip_suffix(s.title)} #{s.artist}")
      end)
      |> Enum.uniq_by(fn
        %Album{id: id} -> id
        other -> other
      end)
      |> Enum.reject(&(match?(%Album{}, &1) and MapSet.member?(rated, &1.id)))
      |> Enum.filter(&has_cover?/1)
      |> Enum.take(@limit)

    shown = MapSet.new(for %Album{id: id} <- to_rate, do: id)

    from_top =
      top_keys
      |> Enum.uniq()
      |> Enum.flat_map(fn key ->
        catalog
        |> Enum.filter(&same_artist?(artist_key(&1.artist.name), key))
        |> Enum.sort_by(& &1.rating_avg, :desc)
      end)
      |> Enum.reject(&(MapSet.member?(rated, &1.id) or MapSet.member?(shown, &1.id)))
      |> Enum.filter(&has_cover?/1)
      |> Enum.take(@limit)

    %{to_rate: to_rate, from_top_artists: from_top}
  end

  defp has_cover?(%Album{cover_url: url}), do: is_binary(url) and not (url =~ "placeholder")
  defp has_cover?(%{cover: url}), do: is_binary(url) and url != ""

  @doc false
  # "Nome (Ao Vivo)", "Nome [Deluxe]" e "Nome - Remastered 2011" viram "Nome".
  def strip_suffix(title) do
    title
    |> String.replace(~r/\s*[\(\[][^\)\]]*[\)\]]/u, "")
    |> String.replace(~r/\s+-\s+.*$/u, "")
    |> String.replace(~r/\s+deluxe(\s+edition)?$/iu, "")
    |> String.trim()
  end

  # título: sem sufixos, acento, caixa; "&" vira "e"; só letras/números separados por um espaço
  defp normalize(text), do: text |> strip_suffix() |> squash()
  defp artist_key(name), do: squash(name)

  defp squash(text) do
    text
    |> Jukeboxd.Catalog.fold()
    |> String.replace("&", " e ")
    |> String.replace(~r/[^\p{L}\p{N}]+/u, " ")
    |> String.trim()
  end

  # mesma faixa de artista, ou um nome contém o outro ("Panda" e "Panda, Ícaro e Gilmar")
  # (nomes curtos só por igualdade: senão "e" ou "mc" casariam com metade do catálogo)
  defp same_artist?(a, b),
    do:
      a == b or
        (String.length(a) >= 4 and String.length(b) >= 4 and
           (String.contains?(a, b) or String.contains?(b, a)))

  defp find_album(catalog, title, artist) do
    {t, a} = {normalize(title), artist_key(artist)}

    Enum.find(catalog, fn album ->
      normalize(album.title) == t and same_artist?(artist_key(album.artist.name), a)
    end)
  end

  # Álbuns cujo artista (normalizado como `squash/1`) bate com algum dos `names` (ver same_artist?).
  # Filtra a tabela de artistas primeiro e só depois carrega os álbuns deles: normalizar o artista
  # de cada álbum do catálogo levava dezenas de segundos com milhares de álbuns importados.
  defp catalog_albums(names) do
    names = Enum.reject(names, &(&1 == ""))

    artist_ids =
      Repo.all(
        from(ar in Artist,
          where:
            fragment(
              "EXISTS (SELECT 1 FROM unnest(?::text[]) n, LATERAL (SELECT trim(regexp_replace(replace(immutable_unaccent(lower(?)), '&', ' e '), '[^[:alnum:]]+', ' ', 'g')) AS key) k WHERE k.key <> '' AND (n = k.key OR (length(n) >= 4 AND length(k.key) >= 4 AND (strpos(n, k.key) > 0 OR strpos(k.key, n) > 0))))",
              ^names,
              ar.name
            ),
          select: ar.id
        )
      )

    Repo.all(from(a in Album, where: a.artist_id in ^artist_ids, preload: :artist))
  end

  defp expires_at(body) do
    DateTime.utc_now()
    |> DateTime.add(body["expires_in"] || 3600)
    |> DateTime.truncate(:second)
  end
end

defmodule Jukeboxd.Spotify do
  @moduledoc """
  Conexão com o Spotify (Authorization Code flow) e sugestões a partir do que a pessoa ouve.
  O cliente HTTP é um behaviour para ser trocado por Mox nos testes. Tokens nunca saem daqui.
  """
  import Ecto.Query
  import Ecto.Changeset, only: [change: 2]

  alias Jukeboxd.Catalog.Album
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
         {:ok, {listened, top_artists}} <- spotify_data(conn) do
      {:ok, match_catalog(user_id, listened, top_artists)}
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
    with {:ok, token} <- access_token(conn),
         {:ok, recent} <- client().get("/me/player/recently-played", token, limit: 50),
         {:ok, top} <-
           client().get("/me/top/tracks", token, time_range: "medium_term", limit: 50),
         {:ok, saved} <- client().get("/me/albums", token, limit: 20),
         {:ok, artists} <-
           client().get("/me/top/artists", token, time_range: "medium_term", limit: 20) do
      listened =
        Enum.map(recent["items"] || [], &get_in(&1, ["track", "album"])) ++
          Enum.map(top["items"] || [], & &1["album"]) ++
          Enum.map(saved["items"] || [], & &1["album"])

      {:ok,
       {listened |> Enum.map(&spotify_album/1) |> Enum.reject(&is_nil/1),
        Enum.map(artists["items"] || [], & &1["name"])}}
    end
  end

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

    catalog =
      Repo.all(
        from(a in Album,
          join: ar in assoc(a, :artist),
          where: fragment("lower(?)", ar.name) in ^names,
          preload: [artist: ar]
        )
      )

    index = Map.new(catalog, &{{normalize(&1.title), artist_key(&1.artist.name)}, &1})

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
        Map.get(index, {normalize(s.title), artist_key(s.artist)}) ||
          Map.put(s, :searchQuery, "#{strip_suffix(s.title)} #{s.artist}")
      end)
      |> Enum.uniq_by(fn
        %Album{id: id} -> id
        other -> other
      end)
      |> Enum.reject(&(match?(%Album{}, &1) and MapSet.member?(rated, &1.id)))
      |> Enum.take(@limit)

    shown = MapSet.new(for %Album{id: id} <- to_rate, do: id)
    by_artist = Enum.group_by(catalog, &artist_key(&1.artist.name))

    from_top =
      top_keys
      |> Enum.uniq()
      |> Enum.flat_map(fn key ->
        by_artist |> Map.get(key, []) |> Enum.sort_by(& &1.rating_avg, :desc)
      end)
      |> Enum.reject(&(MapSet.member?(rated, &1.id) or MapSet.member?(shown, &1.id)))
      |> Enum.take(@limit)

    %{to_rate: to_rate, from_top_artists: from_top}
  end

  @doc false
  # "Nome (Ao Vivo)", "Nome [Deluxe]" e "Nome - Remastered 2011" viram "Nome".
  def strip_suffix(title) do
    title
    |> String.replace(~r/\s*[\(\[][^\)\]]*[\)\]]/u, "")
    |> String.replace(~r/\s+-\s+.*$/u, "")
    |> String.replace(~r/\s+deluxe(\s+edition)?$/iu, "")
    |> String.trim()
  end

  defp normalize(text), do: text |> strip_suffix() |> String.downcase()
  defp artist_key(name), do: name |> String.trim() |> String.downcase()

  defp expires_at(body) do
    DateTime.utc_now()
    |> DateTime.add(body["expires_in"] || 3600)
    |> DateTime.truncate(:second)
  end
end

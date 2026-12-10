defmodule JukeboxdWeb.SpotifyTest do
  # O fallback do Cachex roda em outro processo, então o mock precisa ser global.
  use JukeboxdWeb.ConnCase, async: false

  import Mox

  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo
  alias Jukeboxd.Reviews.Rating
  alias Jukeboxd.Spotify
  alias Jukeboxd.Spotify.Connection

  setup :set_mox_global
  setup :verify_on_exit!

  setup %{conn: conn} do
    previous = Application.get_env(:jukeboxd, :spotify)
    Application.put_env(:jukeboxd, :spotify, client_id: "cid", client_secret: "sec")
    on_exit(fn -> Application.put_env(:jukeboxd, :spotify, previous || []) end)

    conn =
      post(conn, "/api/auth/register", %{
        "name" => "Marina Alves",
        "handle" => "marina.a",
        "email" => "marina@email.com",
        "password" => "senha123"
      })

    %{conn: recycle(conn), user: Repo.get_by!(User, handle: "marina.a")}
  end

  defp connection(user, attrs \\ []) do
    Repo.insert!(
      struct(
        %Connection{
          user_id: user.id,
          access_token: "AT-old",
          refresh_token: "RT-old",
          expires_at: DateTime.add(DateTime.utc_now(), 3600) |> DateTime.truncate(:second)
        },
        attrs
      )
    )
  end

  test "rotas exigem login" do
    conn = build_conn()
    assert conn |> get("/api/spotify/status") |> json_response(401)
    assert conn |> get("/api/spotify/suggestions") |> json_response(401)
    assert conn |> delete("/api/spotify") |> json_response(401)
    assert conn |> get("/api/spotify/connect") |> json_response(401)

    assert conn
           |> get("/api/spotify/callback", %{"state" => "x", "code" => "y"})
           |> redirected_to() ==
             "/profile.html?spotify=erro"
  end

  test "sem as variáveis de ambiente fica indisponível", %{conn: conn} do
    Application.put_env(:jukeboxd, :spotify, client_id: nil, client_secret: nil)

    assert %{"available" => false, "connected" => false} =
             conn |> get("/api/spotify/status") |> json_response(200)
  end

  test "connect redireciona ao Spotify com state guardado na sessão", %{conn: conn} do
    conn = get(conn, "/api/spotify/connect")
    uri = URI.parse(redirected_to(conn, 302))
    query = URI.decode_query(uri.query)

    assert uri.host == "accounts.spotify.com" and uri.path == "/authorize"
    assert query["client_id"] == "cid"
    assert query["scope"] == "user-read-recently-played user-top-read user-library-read"
    assert query["redirect_uri"] == "http://www.example.com:80/api/spotify/callback"
    assert query["state"] == get_session(conn, :spotify_state)
    refute Map.has_key?(query, "client_secret")
  end

  test "callback com state diferente ou ausente é rejeitada", %{conn: conn, user: user} do
    conn = conn |> get("/api/spotify/connect") |> recycle()

    assert conn
           |> get("/api/spotify/callback", %{"state" => "outro", "code" => "c"})
           |> redirected_to() ==
             "/profile.html?spotify=erro"

    assert conn |> get("/api/spotify/callback", %{"code" => "c"}) |> redirected_to() ==
             "/profile.html?spotify=erro"

    refute Spotify.get_connection(user.id)
  end

  test "callback grava a conexão com tokens criptografados", %{conn: conn, user: user} do
    conn = get(conn, "/api/spotify/connect")
    state = get_session(conn, :spotify_state)

    expect(Jukeboxd.SpotifyMock, :token, fn form ->
      assert form[:grant_type] == "authorization_code" and form[:code] == "the-code"
      assert form[:redirect_uri] == "http://www.example.com:80/api/spotify/callback"
      {:ok, %{"access_token" => "AT-plain", "refresh_token" => "RT-plain", "expires_in" => 3600}}
    end)

    expect(Jukeboxd.SpotifyMock, :get, fn "/me", "AT-plain", _ ->
      {:ok, %{"id" => "sp-1", "display_name" => "Marina no Spotify"}}
    end)

    conn =
      conn |> recycle() |> get("/api/spotify/callback", %{"state" => state, "code" => "the-code"})

    assert redirected_to(conn) == "/profile.html?spotify=conectado"

    %{rows: [[access, refresh]]} =
      Repo.query!("select access_token, refresh_token from spotify_connections")

    refute access =~ "AT-plain"
    refute refresh =~ "RT-plain"

    assert %{access_token: "AT-plain", refresh_token: "RT-plain"} =
             Spotify.get_connection(user.id)

    assert %{"available" => true, "connected" => true, "displayName" => "Marina no Spotify"} =
             conn |> recycle() |> get("/api/spotify/status") |> json_response(200)

    # o state é de uso único
    assert conn
           |> recycle()
           |> get("/api/spotify/callback", %{"state" => state, "code" => "x"})
           |> redirected_to() ==
             "/profile.html?spotify=erro"
  end

  test "renova o access token expirado e mantém o refresh token", %{user: user} do
    conn = connection(user, expires_at: ~U[2020-01-01 00:00:00Z])

    expect(Jukeboxd.SpotifyMock, :token, fn form ->
      assert form == [grant_type: "refresh_token", refresh_token: "RT-old"]
      {:ok, %{"access_token" => "AT-new", "expires_in" => 3600}}
    end)

    assert {:ok, "AT-new"} = Spotify.access_token(conn)
    saved = Spotify.get_connection(user.id)
    assert saved.access_token == "AT-new" and saved.refresh_token == "RT-old"
    assert DateTime.compare(saved.expires_at, DateTime.utc_now()) == :gt
  end

  test "invalid_grant no refresh apaga a conexão", %{user: user} do
    conn = connection(user, expires_at: ~U[2020-01-01 00:00:00Z])
    expect(Jukeboxd.SpotifyMock, :token, fn _ -> {:error, :invalid_grant} end)

    assert {:error, :not_connected} = Spotify.access_token(conn)
    refute Spotify.get_connection(user.id)
  end

  test "desconectar apaga a conexão", %{conn: conn, user: user} do
    connection(user)
    assert conn |> delete("/api/spotify") |> response(204)
    refute Spotify.get_connection(user.id)
  end

  defp album(title, artist, type \\ "album"),
    do: %{
      "name" => title,
      "album_type" => type,
      "artists" => [%{"name" => artist}],
      "images" => [%{"url" => "https://i.scdn.co/#{title}"}]
    }

  test "suggestions separa catalogado e não catalogado e exclui já avaliados",
       %{conn: conn, user: user} do
    connection(user)
    banda = Repo.insert!(%Artist{name: "Banda A"})
    top = Repo.insert!(%Artist{name: "Banda Top"})
    rated = Repo.insert!(%Album{title: "Disco Um", artist_id: banda.id})
    dois = Repo.insert!(%Album{title: "Disco Dois", artist_id: banda.id})
    top_lp = Repo.insert!(%Album{title: "Top LP", artist_id: top.id})
    Repo.insert!(%Rating{user_id: user.id, album_id: rated.id, value: 8})

    stub(Jukeboxd.SpotifyMock, :get, fn
      "/me/player/recently-played", "AT-old", _ ->
        {:ok,
         %{
           "items" => [
             %{"track" => %{"album" => album("Disco Um (Deluxe Edition)", "Banda A")}},
             %{"track" => %{"album" => album("Disco Dois - Remastered 2011", "banda a")}},
             %{"track" => %{"album" => album("Só um Single", "Banda A", "single")}}
           ]
         }}

      "/me/top/tracks", _, _ ->
        {:ok, %{"items" => [%{"album" => album("Fora do Catálogo (Ao Vivo)", "Outra Banda")}]}}

      "/me/albums", _, _ ->
        {:ok, %{"items" => [%{"album" => album("Disco Dois", "Banda A")}]}}

      "/me/top/artists", _, _ ->
        {:ok, %{"items" => [%{"name" => "Banda Top"}, %{"name" => "Banda A"}]}}
    end)

    body = conn |> get("/api/spotify/suggestions") |> json_response(200)

    assert [%{"id" => id}, outside] = body["toRate"]
    assert id == dois.id

    assert outside == %{
             "title" => "Fora do Catálogo (Ao Vivo)",
             "artist" => "Outra Banda",
             "cover" => "https://i.scdn.co/Fora do Catálogo (Ao Vivo)",
             "searchQuery" => "Fora do Catálogo Outra Banda"
           }

    assert Enum.map(body["fromTopArtists"], & &1["id"]) == [top_lp.id]
  end

  test "suggestions sem conexão responde 404", %{conn: conn} do
    assert conn |> get("/api/spotify/suggestions") |> json_response(404)
  end
end

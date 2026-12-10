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

  test "as 4 chamadas ao Spotify rodam em paralelo e pedidos simultâneos dividem a busca", %{
    user: user
  } do
    connection(user)
    calls = :counters.new(1, [])

    stub(Jukeboxd.SpotifyMock, :get, fn _path, "AT-old", _opts ->
      :counters.add(calls, 1, 1)
      Process.sleep(300)
      {:ok, %{"items" => []}}
    end)

    {micros, results} =
      :timer.tc(fn ->
        [
          Task.async(fn -> Spotify.suggestions(user.id) end),
          Task.async(fn -> Spotify.recent(user.id) end)
        ]
        |> Task.await_many(5_000)
      end)

    assert [{:ok, _}, {:ok, []}] = results
    # em sequência seriam 1200 ms; duas buscas simultâneas da mesma chave contam uma vez só
    assert :counters.get(calls, 1) == 4
    assert micros < 700_000
  end

  test "falha em uma das chamadas vira erro", %{user: user} do
    connection(user)

    stub(Jukeboxd.SpotifyMock, :get, fn
      "/me/albums", _, _ -> {:error, :boom}
      _, _, _ -> {:ok, %{"items" => []}}
    end)

    assert {:error, :boom} = Spotify.suggestions(user.id)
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

    dois =
      Repo.insert!(%Album{title: "Disco Dois", artist_id: banda.id, cover_url: "https://c/2.jpg"})

    top_lp =
      Repo.insert!(%Album{title: "Top LP", artist_id: top.id, cover_url: "https://c/3.jpg"})

    # catalogado sem capa real e fora do catálogo sem imagem não são sugeridos
    Repo.insert!(%Album{title: "Top Sem Capa", artist_id: top.id})

    Repo.insert!(%Album{
      title: "Top Placeholder",
      artist_id: top.id,
      cover_url: "/images/cover-placeholder.svg"
    })

    Repo.insert!(%Rating{user_id: user.id, album_id: rated.id, value: 8})

    stub(Jukeboxd.SpotifyMock, :get, fn
      "/me/player/recently-played", "AT-old", _ ->
        {:ok,
         %{
           "items" => [
             %{"track" => %{"album" => album("Disco Um (Deluxe Edition)", "Banda A")}},
             %{"track" => %{"album" => album("Disco Dois - Remastered 2011", "banda a")}},
             %{"track" => %{"album" => album("Só um Single", "Banda A", "single")}},
             %{"track" => %{"album" => Map.put(album("Sem Imagem", "Outra Banda"), "images", [])}}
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

  test "recent agrupa faixas em álbuns distintos com capa e liga ao catálogo", %{
    conn: conn,
    user: user
  } do
    connection(user)
    banda = Repo.insert!(%Artist{name: "Banda A"})
    disco = Repo.insert!(%Album{title: "Disco Um", artist_id: banda.id})

    track = fn name, alb, artist, images ->
      %{
        "played_at" => "2026-12-01T10:00:00Z",
        "track" => %{
          "name" => name,
          "artists" => [%{"name" => artist}],
          "album" => %{"name" => alb, "images" => images}
        }
      }
    end

    img = [%{"url" => "https://i.scdn.co/x"}]

    stub(Jukeboxd.SpotifyMock, :get, fn
      "/me/player/recently-played", _, _ ->
        {:ok,
         %{
           "items" => [
             track.("Faixa 1", "Disco Um (Deluxe)", "banda a", img),
             track.("Faixa 2", "Fora (Ao Vivo)", "Outra", img),
             track.("Faixa 3", "disco um (deluxe)", "Banda A", img),
             track.("Sem Capa", "Disco Um", "Banda A", [])
           ]
         }}

      _, _, _ ->
        {:ok, %{"items" => []}}
    end)

    assert %{"items" => [one, two]} = conn |> get("/api/spotify/recent") |> json_response(200)

    assert one == %{
             "artist" => "banda a",
             "albumTitle" => "Disco Um (Deluxe)",
             "cover" => "https://i.scdn.co/x",
             "playedAt" => "2026-12-01T10:00:00Z",
             "albumId" => disco.id,
             "searchQuery" => "Disco Um banda a"
           }

    assert two["albumId"] == nil and two["searchQuery"] == "Fora Outra"
  end

  test "casa com o catálogo ignorando acento, & e sufixos, e artista contido", %{
    conn: conn,
    user: user
  } do
    connection(user)
    menos = Repo.insert!(%Artist{name: "Menos & Mais"})
    panda = Repo.insert!(%Artist{name: "Panda"})

    molho =
      Repo.insert!(%Album{title: "Molho", artist_id: menos.id, cover_url: "https://c/m.jpg"})

    rock =
      Repo.insert!(%Album{title: "Cabeça", artist_id: panda.id, cover_url: "https://c/p.jpg"})

    stub(Jukeboxd.SpotifyMock, :get, fn
      "/me/player/recently-played", _, _ ->
        {:ok,
         %{
           "items" => [
             %{"track" => %{"album" => album("MOLHO (Ao Vivo)", "Menos é Mais")}},
             %{"track" => %{"album" => album("Cabeça", "Panda, Ícaro e Gilmar")}},
             %{"track" => %{"album" => album("Inédito (Deluxe)", "Menos é Mais")}}
           ]
         }}

      _, _, _ ->
        {:ok, %{"items" => []}}
    end)

    body = conn |> get("/api/spotify/suggestions") |> json_response(200)
    assert [%{"id" => a}, %{"id" => b}, outside] = body["toRate"]
    assert Enum.sort([a, b]) == Enum.sort([molho.id, rock.id])
    # a busca (várias palavras) encontra um disco importado com esse título e artista
    assert outside["searchQuery"] == "Inédito Menos é Mais"

    Repo.insert!(%Album{title: "Inédito", artist_id: menos.id})

    assert [%{title: "Inédito"}] =
             Jukeboxd.Catalog.list_albums(%{"q" => outside["searchQuery"]})
  end

  test "recent exige conexão", %{conn: conn} do
    assert conn |> get("/api/spotify/recent") |> json_response(404)
    assert build_conn() |> get("/api/spotify/recent") |> json_response(401)
  end

  test "suggestions sem conexão responde 404", %{conn: conn} do
    assert conn |> get("/api/spotify/suggestions") |> json_response(404)
  end
end

defmodule JukeboxdWeb.AuditSliceTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.aud",
    "email" => "marina.aud@email.com",
    "password" => "senha1234"
  }

  setup %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Teste"})
    %{conn: post(conn, "/api/auth/register", @params), artist: artist}
  end

  defp album!(artist, attrs),
    do: Repo.insert!(struct(%Album{artist_id: artist.id, title: "Disco"}, attrs))

  describe "diário com nota (5b)" do
    test "grava a escuta e a nota do álbum", %{conn: conn, artist: artist} do
      album = album!(artist, [])
      body = %{"albumId" => album.id, "rating" => 4.5}

      assert %{"data" => %{"id" => _}} =
               conn |> recycle() |> post("/api/diary", body) |> json_response(201)

      assert %{"data" => %{"userRating" => 9, "ratingsCount" => 1}} =
               conn |> recycle() |> get("/api/albums/#{album.id}") |> json_response(200)
    end

    test "nota inválida devolve 422 e não cria a escuta", %{conn: conn, artist: artist} do
      album = album!(artist, [])
      body = %{"albumId" => album.id, "rating" => 7}
      assert conn |> recycle() |> post("/api/diary", body) |> json_response(422)

      assert %{"data" => []} =
               conn |> recycle() |> get("/api/users/marina.aud/diary") |> json_response(200)
    end
  end

  describe "feed para visitante (7)" do
    test "devolve atividade pública geral sem login", %{conn: conn, artist: artist} do
      album = album!(artist, [])

      conn
      |> recycle()
      |> put("/api/albums/#{album.id}/rating", %{"value" => 5})
      |> json_response(200)

      assert %{"data" => [%{"verb" => _, "actor" => %{"handle" => "@marina.aud"}}]} =
               Phoenix.ConnTest.build_conn() |> get("/api/feed") |> json_response(200)
    end

    test "visitante vê só notas e resenhas, não favoritos", %{conn: conn, artist: artist} do
      rated = album!(artist, title: "Com Nota")
      favorited = album!(artist, title: "Favorito")

      conn
      |> recycle()
      |> put("/api/albums/#{rated.id}/rating", %{"value" => 4})
      |> json_response(200)

      conn |> recycle() |> put("/api/albums/#{favorited.id}/favorite") |> response(200)

      verbs =
        Phoenix.ConnTest.build_conn()
        |> get("/api/feed")
        |> json_response(200)
        |> Map.fetch!("data")
        |> Enum.map(& &1["verb"])

      assert verbs == ["rated"]
    end
  end

  describe "busca de álbuns (8)" do
    test "ordem padrão: mais avaliados primeiro, depois título; title explícito mantém", %{
      conn: conn,
      artist: artist
    } do
      album!(artist, title: "Aaa", ratings_count: 0)
      album!(artist, title: "Zzz", ratings_count: 3)
      album!(artist, title: "Mmm", ratings_count: 3)

      get_titles = fn q ->
        conn
        |> recycle()
        |> get("/api/search?type=albums" <> q)
        |> json_response(200)
        |> get_in(["data", "albums"])
        |> Enum.map(& &1["title"])
      end

      assert get_titles.("") == ["Mmm", "Zzz", "Aaa"]
      assert get_titles.("&sort=title") == ["Aaa", "Mmm", "Zzz"]
    end

    test "com termo, álbum avaliado no app vem antes de artista homônimo sem notas", %{
      conn: conn,
      artist: artist
    } do
      homonimo = Repo.insert!(%Artist{name: "Vidro"})
      album!(homonimo, title: "Glöd", ratings_count: 0)
      album!(artist, title: "Disco de Vidro", ratings_count: 4)

      titles =
        conn
        |> recycle()
        |> get("/api/search?type=albums&q=vidro")
        |> json_response(200)
        |> get_in(["data", "albums"])
        |> Enum.map(& &1["title"])

      assert hd(titles) == "Disco de Vidro"
    end
  end

  describe "lançamentos da home (9)" do
    test "sem capa e duplicados de título+artista ficam de fora", %{conn: conn, artist: artist} do
      album!(artist, title: "Com Capa", cover_url: "https://x/a.jpg", release_year: 2025)
      album!(artist, title: "Sem Capa", cover_url: nil, release_year: 2025)
      album!(artist, title: "Dup", cover_url: "https://x/b.jpg", release_year: 2024)
      album!(artist, title: "dup ", cover_url: "https://x/c.jpg", release_year: 2024)

      titles =
        conn
        |> recycle()
        |> get("/api/albums?sort=year&limit=6")
        |> json_response(200)
        |> Map.fetch!("data")
        |> Enum.map(& &1["title"])

      assert "Sem Capa" not in titles
      assert length(titles) == 2
      assert "Com Capa" in titles
    end
  end
end

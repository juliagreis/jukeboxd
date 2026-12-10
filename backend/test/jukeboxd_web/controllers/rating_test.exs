defmodule JukeboxdWeb.RatingTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist, Track}
  alias Jukeboxd.Repo

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.a",
    "email" => "marina@email.com",
    "password" => "senha123"
  }

  setup %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Teste"})
    album = Repo.insert!(%Album{title: "Disco Teste", artist_id: artist.id})
    %{conn: post(conn, "/api/auth/register", @params), album: album}
  end

  # O avg() do Postgres vem como Decimal; antes da correção a nota era desfeita com ArithmeticError.
  test "dar nota grava e atualiza a média do álbum", %{conn: conn, album: album} do
    conn
    |> recycle()
    |> put("/api/albums/#{album.id}/rating", %{"value" => 4.5})
    |> json_response(200)

    assert %{"data" => %{"rating" => 4.5, "ratingsCount" => 1, "userRating" => 9}} =
             conn |> recycle() |> get("/api/albums/#{album.id}") |> json_response(200)

    assert %{"data" => %{"averageRating" => 4.5}} =
             conn |> recycle() |> get("/api/me/stats") |> json_response(200)
  end

  # Quem só dá nota (sem registrar escuta) via a tela de estatísticas toda zerada.
  test "nota sem escuta no diário conta nas estatísticas, sem contar duas vezes", %{
    conn: conn,
    album: album
  } do
    conn |> recycle() |> put("/api/albums/#{album.id}/rating", %{"value" => 4})

    assert %{"data" => %{"listens" => 1, "albums" => 1, "artists" => 1, "topAlbums" => [_]}} =
             conn |> recycle() |> get("/api/me/stats") |> json_response(200)

    assert %{"data" => [year | _]} =
             conn |> recycle() |> get("/api/me/stats/years") |> json_response(200)

    assert year == Date.utc_today().year

    conn
    |> recycle()
    |> post("/api/diary", %{
      "albumId" => album.id,
      "listenedOn" => Date.to_iso8601(Date.utc_today())
    })
    |> json_response(201)

    assert %{"data" => %{"listens" => 1}} =
             conn |> recycle() |> get("/api/me/stats") |> json_response(200)
  end

  # Sem o id, a lista de faixas do álbum não vira link e a página da faixa fica inacessível.
  test "faixas do álbum vêm com id", %{conn: conn, album: album} do
    track = Repo.insert!(%Track{album_id: album.id, position: 1, title: "Faixa Um"})

    assert %{"data" => [%{"id" => id, "title" => "Faixa Um"}]} =
             conn |> recycle() |> get("/api/albums/#{album.id}/tracks") |> json_response(200)

    assert id == track.id
  end
end

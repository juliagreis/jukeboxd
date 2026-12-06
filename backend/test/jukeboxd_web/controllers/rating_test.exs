defmodule JukeboxdWeb.RatingTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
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
end

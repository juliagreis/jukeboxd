defmodule JukeboxdWeb.ProfilePaginationTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  test "diário do perfil pagina com hasMore e tolera limit inválido", %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Diário"})
    album = Repo.insert!(%Album{title: "Disco Diário", artist_id: artist.id})

    session =
      post(conn, "/api/auth/register", %{
        "name" => "Diária Teste",
        "handle" => "diaria.teste",
        "email" => "diaria@email.com",
        "password" => "senha1234"
      })

    for day <- ["2026-01-01", "2026-01-02", "2026-01-03"] do
      resp =
        session
        |> recycle()
        |> post("/api/diary", %{"albumId" => album.id, "listenedOn" => day})

      assert json_response(resp, 201)
    end

    first = conn |> get("/api/users/diaria.teste/diary", %{"limit" => "2", "page" => "1"})
    assert %{"data" => [_, _], "hasMore" => true} = json_response(first, 200)

    second = conn |> get("/api/users/diaria.teste/diary", %{"limit" => "2", "page" => "2"})
    assert %{"data" => [_], "hasMore" => false} = json_response(second, 200)

    garbage = conn |> get("/api/users/diaria.teste/diary", %{"limit" => "5abc", "page" => "x"})
    assert %{"data" => [_, _, _], "hasMore" => false} = json_response(garbage, 200)
  end

  test "resenhas do perfil informam hasMore", %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Resenha"})
    album = Repo.insert!(%Album{title: "Disco Resenha", artist_id: artist.id})

    session =
      post(conn, "/api/auth/register", %{
        "name" => "Resenhista",
        "handle" => "resenhista",
        "email" => "resenhista@email.com",
        "password" => "senha1234"
      })

    for n <- 1..3 do
      resp =
        session
        |> recycle()
        |> post("/api/albums/#{album.id}/reviews", %{"body" => "Resenha número #{n}"})

      assert json_response(resp, 201)
    end

    first = conn |> get("/api/users/resenhista/reviews", %{"limit" => "2"})
    assert %{"data" => [_, _], "hasMore" => true} = json_response(first, 200)

    last = conn |> get("/api/users/resenhista/reviews", %{"limit" => "2", "page" => "2"})
    assert %{"data" => [_], "hasMore" => false} = json_response(last, 200)
  end
end

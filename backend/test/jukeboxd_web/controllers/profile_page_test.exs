defmodule JukeboxdWeb.ProfilePageTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  defp register(conn, handle) do
    conn =
      post(conn, "/api/auth/register", %{
        "name" => "Pessoa #{handle}",
        "handle" => handle,
        "email" => "#{handle}@email.com",
        "password" => "senha1234"
      })

    recycle(conn)
  end

  test "GET /users/:handle/page junta as seções iguais aos endpoints individuais", %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Página"})
    album = Repo.insert!(%Album{title: "Disco Página", artist_id: artist.id})
    owner = register(conn, "dona.pagina")

    assert owner
           |> post("/api/diary", %{"albumId" => album.id, "listenedOn" => "2026-01-01"})
           |> json_response(201)

    viewer = register(build_conn(), "visita.pagina")

    assert %{"data" => page} = viewer |> get("/api/users/dona.pagina/page") |> json_response(200)

    assert %{"data" => user} = viewer |> get("/api/users/dona.pagina") |> json_response(200)
    assert page["user"] == user

    for {key, path} <- [
          {"diary", "diary"},
          {"reviews", "reviews"},
          {"favorites", "favorites"},
          {"lists", "lists"},
          {"followedLists", "followed-lists"},
          {"followers", "followers"},
          {"following", "following"},
          {"compatibility", "compatibility"}
        ] do
      assert page[key] == viewer |> get("/api/users/dona.pagina/#{path}") |> json_response(200),
             "seção #{key}"
    end

    assert page["ratings"] ==
             viewer
             |> get("/api/users/dona.pagina/ratings", %{"limit" => "100"})
             |> json_response(200)

    assert [%{"albumId" => _}] = page["diary"]["data"]
  end

  test "visitante e o próprio perfil não recebem compatibilidade; handle inexistente é 404", %{
    conn: conn
  } do
    owner = register(conn, "solo.pagina")

    assert %{"data" => %{"compatibility" => nil, "user" => %{"handle" => "@solo.pagina"}}} =
             owner |> get("/api/users/solo.pagina/page") |> json_response(200)

    assert %{"data" => %{"compatibility" => nil}} =
             build_conn() |> get("/api/users/solo.pagina/page") |> json_response(200)

    assert build_conn() |> get("/api/users/ninguem/page") |> json_response(404)
  end
end

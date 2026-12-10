defmodule JukeboxdWeb.ListFollowTest do
  use JukeboxdWeb.ConnCase, async: true
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.{Accounts, Repo}

  defp user!(handle) do
    {:ok, u} =
      Accounts.register_user(%{
        "name" => "Pessoa #{handle}",
        "handle" => handle,
        "email" => "#{handle}@email.com",
        "password" => "senha1234"
      })

    u
  end

  defp login(handle),
    do:
      Phoenix.ConnTest.build_conn()
      |> post("/api/auth/login", %{"email" => "#{handle}@email.com", "password" => "senha1234"})

  defp album!(title) do
    artist = Repo.insert!(%Artist{name: "Banda #{title}"})
    Repo.insert!(%Album{title: title, artist_id: artist.id})
  end

  defp list!(owner, attrs \\ %{"title" => "Synth essencial"}) do
    %{"data" => %{"id" => id}} =
      login(owner) |> recycle() |> post("/api/lists", attrs) |> json_response(201)

    id
  end

  defp notifications(handle),
    do: login(handle) |> recycle() |> get("/api/notifications") |> json_response(200)

  test "filter=following e followed-lists listam só o que a pessoa segue" do
    user!("bia.fl")
    user!("leo.fl")
    seguida = list!("bia.fl")
    _outra = list!("bia.fl", %{"title" => "Outra"})

    leo = login("leo.fl")
    leo |> recycle() |> put("/api/lists/#{seguida}/follow") |> json_response(200)

    assert %{"data" => [%{"id" => ^seguida}]} =
             leo |> recycle() |> get("/api/lists?filter=following") |> json_response(200)

    assert %{"data" => [%{"id" => ^seguida}]} =
             build_conn() |> get("/api/users/leo.fl/followed-lists") |> json_response(200)

    # sem login, filter=following vem vazio
    assert %{"data" => []} =
             build_conn() |> get("/api/lists?filter=following") |> json_response(200)

    assert build_conn() |> get("/api/users/nao.existe/followed-lists") |> response(404)
  end

  test "seguidor é notificado ao entrar álbum; dono e quem deixou de seguir, não" do
    user!("bia.ln")
    user!("leo.ln")
    user!("zeca.ln")
    list_id = list!("bia.ln")
    leo = login("leo.ln")
    zeca = login("zeca.ln")
    leo |> recycle() |> put("/api/lists/#{list_id}/follow") |> json_response(200)
    zeca |> recycle() |> put("/api/lists/#{list_id}/follow") |> json_response(200)
    zeca |> recycle() |> delete("/api/lists/#{list_id}/follow") |> json_response(200)

    album = album!("Fita Cassete")

    login("bia.ln")
    |> recycle()
    |> post("/api/lists/#{list_id}/items", %{"albumId" => album.id})
    |> json_response(201)

    assert %{"unreadCount" => 1, "data" => [n]} = notifications("leo.ln")
    assert n["type"] == "list_item"
    assert n["actor"]["handle"] == "@bia.ln"
    assert n["list"] == %{"id" => list_id, "title" => "Synth essencial"}
    assert n["album"] == %{"id" => album.id, "title" => "Fita Cassete"}
    assert %{"data" => []} = notifications("bia.ln")
    assert %{"data" => []} = notifications("zeca.ln")
  end
end

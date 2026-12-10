defmodule JukeboxdWeb.HomeTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Accounts
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  @sections ~w(feed lastRating newest popular recommendations suggestions)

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
      build_conn()
      |> post("/api/auth/login", %{"email" => "#{handle}@email.com", "password" => "senha1234"})
      |> recycle()

  test "visitante recebe todas as seções num só JSON, sem último disco", %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Home"})
    Repo.insert!(%Album{title: "Disco Home", artist_id: artist.id})

    body = conn |> get("/api/home") |> json_response(200)

    assert body |> Map.keys() |> Enum.sort() == @sections
    assert body["lastRating"] == nil
    assert [%{"title" => "Disco Home"}] = body["popular"]
    assert is_list(body["feed"]) and is_list(body["suggestions"])
  end

  test "logado recebe o último disco avaliado e as sugestões sem ele mesmo" do
    user!("ana.home")
    user!("beto.home")
    artist = Repo.insert!(%Artist{name: "Banda Nota"})
    album = Repo.insert!(%Album{title: "Disco Nota", artist_id: artist.id})
    conn = login("ana.home")

    conn
    |> recycle()
    |> put("/api/albums/#{album.id}/rating", %{"value" => 4})
    |> json_response(200)

    body = conn |> recycle() |> get("/api/home") |> json_response(200)

    assert %{"title" => "Disco Nota", "userRating" => 4.0} = body["lastRating"]
    assert Enum.map(body["suggestions"], & &1["handle"]) == ["@beto.home"]
  end
end

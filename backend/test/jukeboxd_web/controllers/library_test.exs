defmodule JukeboxdWeb.LibraryTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.lib",
    "email" => "marina.lib@email.com",
    "password" => "senha1234"
  }

  setup %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Teste"})
    album = Repo.insert!(%Album{title: "Disco Teste", artist_id: artist.id})
    %{conn: post(conn, "/api/auth/register", @params), album: album}
  end

  describe "favoritos" do
    test "favoritar é idempotente e aparece no perfil", %{conn: conn, album: album} do
      path = "/api/albums/#{album.id}/favorite"

      assert %{"data" => %{"favorited" => true}} =
               conn |> recycle() |> put(path) |> json_response(200)

      assert %{"data" => %{"favorited" => true}} =
               conn |> recycle() |> put(path) |> json_response(200)

      assert %{"data" => [%{"id" => id}]} =
               conn |> recycle() |> get("/api/users/marina.lib/favorites") |> json_response(200)

      assert id == album.id
    end

    test "desfavoritar remove o álbum do perfil", %{conn: conn, album: album} do
      path = "/api/albums/#{album.id}/favorite"
      conn |> recycle() |> put(path) |> json_response(200)

      assert %{"data" => %{"favorited" => false}} =
               conn |> recycle() |> delete(path) |> json_response(200)

      assert %{"data" => []} =
               conn |> recycle() |> get("/api/users/marina.lib/favorites") |> json_response(200)
    end

    test "álbum inexistente devolve 404", %{conn: conn} do
      path = "/api/albums/#{Ecto.UUID.generate()}/favorite"
      assert conn |> recycle() |> put(path) |> json_response(404)
    end

    test "visitante não favorita (401)", %{album: album} do
      path = "/api/albums/#{album.id}/favorite"
      assert Phoenix.ConnTest.build_conn() |> put(path) |> json_response(401)
    end
  end

  describe "diário" do
    test "registra uma escuta com a data informada", %{conn: conn, album: album} do
      body = %{"albumId" => album.id, "listenedOn" => "2026-01-15", "note" => "Ótimo"}
      resp = conn |> recycle() |> post("/api/diary", body)
      assert %{"data" => %{"id" => _}} = json_response(resp, 201)
    end

    test "sem data usa a de hoje", %{conn: conn, album: album} do
      resp = conn |> recycle() |> post("/api/diary", %{"albumId" => album.id})
      assert %{"data" => %{"id" => _}} = json_response(resp, 201)
    end

    test "data muito no futuro devolve 422", %{conn: conn, album: album} do
      future = Date.utc_today() |> Date.add(10) |> Date.to_iso8601()
      body = %{"albumId" => album.id, "listenedOn" => future}
      resp = conn |> recycle() |> post("/api/diary", body)
      assert %{"errors" => %{"listened_on" => [_ | _]}} = json_response(resp, 422)
    end

    test "a dona apaga a entrada e depois ela não existe mais", %{conn: conn, album: album} do
      created = conn |> recycle() |> post("/api/diary", %{"albumId" => album.id})
      %{"data" => %{"id" => id}} = json_response(created, 201)

      assert conn |> recycle() |> delete("/api/diary/#{id}") |> response(204)
      assert conn |> recycle() |> delete("/api/diary/#{id}") |> json_response(404)
    end

    test "outra pessoa não apaga a entrada (404)", %{conn: conn, album: album} do
      created = conn |> recycle() |> post("/api/diary", %{"albumId" => album.id})
      %{"data" => %{"id" => id}} = json_response(created, 201)

      other = %{@params | "handle" => "outra.lib", "email" => "outra.lib@email.com"}
      other_conn = Phoenix.ConnTest.build_conn() |> post("/api/auth/register", other)

      assert other_conn |> recycle() |> delete("/api/diary/#{id}") |> json_response(404)
    end
  end
end

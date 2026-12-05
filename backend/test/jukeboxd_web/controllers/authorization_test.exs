defmodule JukeboxdWeb.AuthorizationTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  defp signup(handle) do
    params = %{
      "name" => "Pessoa #{handle}",
      "handle" => handle,
      "email" => "#{handle}@email.com",
      "password" => "senha1234"
    }

    Phoenix.ConnTest.build_conn() |> post("/api/auth/register", params)
  end

  defp as(conn), do: recycle(conn)

  defp album! do
    artist = Repo.insert!(%Artist{name: "Banda Teste"})
    Repo.insert!(%Album{title: "Disco Teste", artist_id: artist.id})
  end

  defp create_review!(owner, album) do
    resp =
      owner |> as() |> post("/api/albums/#{album.id}/reviews", %{"body" => "Resenha da dona"})

    %{"data" => %{"id" => id}} = json_response(resp, 201)
    id
  end

  describe "resenhas" do
    test "outra pessoa não edita nem apaga a resenha (403) e a dona consegue" do
      owner = signup("dona.resenha")
      other = signup("outra.pessoa")
      id = create_review!(owner, album!())

      edit = other |> as() |> patch("/api/reviews/#{id}", %{"body" => "Invadida"})
      assert %{"error" => _} = json_response(edit, 403)

      delete = other |> as() |> delete("/api/reviews/#{id}")
      assert json_response(delete, 403)

      ok = owner |> as() |> patch("/api/reviews/#{id}", %{"body" => "Editada pela dona"})
      assert json_response(ok, 200)

      gone = owner |> as() |> delete("/api/reviews/#{id}")
      assert response(gone, 204)
    end

    test "visitante não publica resenha (401)", %{conn: conn} do
      album = album!()
      resp = post(conn, "/api/albums/#{album.id}/reviews", %{"body" => "Sem login"})
      assert json_response(resp, 401)
    end
  end

  describe "listas" do
    test "isPublic=false cria lista privada, invisível para outras pessoas e visitantes", %{
      conn: conn
    } do
      owner = signup("dona.lista")
      other = signup("outra.lista")

      created =
        owner |> as() |> post("/api/lists", %{"title" => "Minha lista", "isPublic" => false})

      assert %{"data" => %{"id" => id, "isPublic" => false}} = json_response(created, 201)

      assert owner |> as() |> get("/api/lists/#{id}") |> json_response(200)
      assert other |> as() |> get("/api/lists/#{id}") |> json_response(404)
      assert conn |> get("/api/lists/#{id}") |> json_response(404)

      like = other |> as() |> put("/api/lists/#{id}/like")
      assert json_response(like, 404)
    end

    test "lista pública não é editada nem apagada por outra pessoa (403)" do
      owner = signup("dona.publica")
      other = signup("outra.publica")

      created =
        owner |> as() |> post("/api/lists", %{"title" => "Pública", "isPublic" => true})

      assert %{"data" => %{"id" => id, "isPublic" => true}} = json_response(created, 201)

      edit = other |> as() |> patch("/api/lists/#{id}", %{"title" => "Invadida"})
      assert json_response(edit, 403)

      delete = other |> as() |> delete("/api/lists/#{id}")
      assert json_response(delete, 403)

      assert owner |> as() |> delete("/api/lists/#{id}") |> response(204)
    end

    test "isPublic também é aceito na edição" do
      owner = signup("dona.edicao")
      created = owner |> as() |> post("/api/lists", %{"title" => "Alternante"})
      assert %{"data" => %{"id" => id}} = json_response(created, 201)

      updated = owner |> as() |> patch("/api/lists/#{id}", %{"isPublic" => false})
      assert %{"data" => %{"isPublic" => false}} = json_response(updated, 200)
    end
  end

  describe "senha" do
    test "exige pelo menos 8 caracteres", %{conn: conn} do
      base = %{"name" => "Teste Senha", "handle" => "teste.senha", "email" => "senha@email.com"}

      short = post(conn, "/api/auth/register", Map.put(base, "password", "1234567"))
      assert %{"errors" => %{"password" => [_ | _]}} = json_response(short, 422)

      ok = post(conn, "/api/auth/register", Map.put(base, "password", "12345678"))
      assert json_response(ok, 201)
    end
  end
end

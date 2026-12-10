defmodule JukeboxdWeb.ListsTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.lst",
    "email" => "marina.lst@email.com",
    "password" => "senha1234"
  }

  setup %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Teste"})
    one = Repo.insert!(%Album{title: "Disco Um", artist_id: artist.id})
    two = Repo.insert!(%Album{title: "Disco Dois", artist_id: artist.id})
    conn = post(conn, "/api/auth/register", @params)
    created = conn |> recycle() |> post("/api/lists", %{"title" => "Favoritos do ano"})
    %{"data" => %{"id" => list_id}} = json_response(created, 201)
    %{conn: conn, one: one, two: two, list_id: list_id}
  end

  defp add_item(conn, list_id, album) do
    conn |> recycle() |> post("/api/lists/#{list_id}/items", %{"albumId" => album.id})
  end

  test "lista nova começa pública e vazia", %{conn: conn, list_id: list_id} do
    assert %{"data" => %{"title" => "Favoritos do ano", "isPublic" => true, "items" => []}} =
             conn |> recycle() |> get("/api/lists/#{list_id}") |> json_response(200)
  end

  test "listas trazem até 4 capas dos álbuns, na ordem, sem placeholder", ctx do
    %{conn: conn, one: one, two: two, list_id: list_id} = ctx
    Repo.update!(Ecto.Changeset.change(one, cover_url: "https://c/um.jpg"))
    Repo.update!(Ecto.Changeset.change(two, cover_url: "/images/cover-placeholder.svg"))
    add_item(conn, list_id, two)
    add_item(conn, list_id, one)

    assert %{"data" => [%{"id" => ^list_id, "covers" => ["https://c/um.jpg"]}]} =
             conn |> recycle() |> get("/api/users/marina.lst/lists") |> json_response(200)

    assert %{"data" => %{"covers" => ["https://c/um.jpg"]}} =
             conn |> recycle() |> get("/api/lists/#{list_id}") |> json_response(200)
  end

  test "título em branco devolve 422", %{conn: conn} do
    resp = conn |> recycle() |> post("/api/lists", %{"title" => ""})
    assert %{"errors" => %{"title" => [_ | _]}} = json_response(resp, 422)
  end

  test "itens entram em ordem e o mesmo álbum não entra duas vezes", ctx do
    %{conn: conn, one: one, two: two, list_id: list_id} = ctx

    assert %{"data" => %{"position" => 1}} = conn |> add_item(list_id, one) |> json_response(201)
    assert %{"data" => %{"position" => 2}} = conn |> add_item(list_id, two) |> json_response(201)

    duplicate = conn |> add_item(list_id, one) |> json_response(422)
    assert %{"errors" => %{"album_id" => ["já está na lista"]}} = duplicate

    assert %{"data" => %{"items" => [first, second]}} =
             conn |> recycle() |> get("/api/lists/#{list_id}") |> json_response(200)

    assert first["album"]["id"] == one.id
    assert second["album"]["id"] == two.id
  end

  test "remover um item o tira da lista", %{conn: conn, one: one, list_id: list_id} do
    %{"data" => %{"id" => item_id}} = conn |> add_item(list_id, one) |> json_response(201)

    assert conn |> recycle() |> delete("/api/lists/#{list_id}/items/#{item_id}") |> response(204)

    assert %{"data" => %{"items" => []}} =
             conn |> recycle() |> get("/api/lists/#{list_id}") |> json_response(200)
  end

  test "reordenar troca as posições", ctx do
    %{conn: conn, one: one, two: two, list_id: list_id} = ctx
    %{"data" => %{"id" => first}} = conn |> add_item(list_id, one) |> json_response(201)
    %{"data" => %{"id" => second}} = conn |> add_item(list_id, two) |> json_response(201)

    path = "/api/lists/#{list_id}/items/order"
    assert conn |> recycle() |> put(path, %{"itemIds" => [second, first]}) |> response(204)

    assert %{"data" => %{"items" => [%{"id" => ^second}, %{"id" => ^first}]}} =
             conn |> recycle() |> get("/api/lists/#{list_id}") |> json_response(200)
  end

  test "reordenar sem todos os itens devolve 422", ctx do
    %{conn: conn, one: one, two: two, list_id: list_id} = ctx
    %{"data" => %{"id" => first}} = conn |> add_item(list_id, one) |> json_response(201)
    conn |> add_item(list_id, two) |> json_response(201)

    path = "/api/lists/#{list_id}/items/order"
    resp = conn |> recycle() |> put(path, %{"itemIds" => [first]})
    assert %{"errors" => %{"itemIds" => [_ | _]}} = json_response(resp, 422)
  end

  test "curtir e seguir uma lista", %{conn: conn, list_id: list_id} do
    assert %{"data" => %{"active" => true}} =
             conn |> recycle() |> put("/api/lists/#{list_id}/like") |> json_response(200)

    assert %{"data" => %{"active" => false}} =
             conn |> recycle() |> delete("/api/lists/#{list_id}/like") |> json_response(200)

    assert %{"data" => %{"active" => true}} =
             conn |> recycle() |> put("/api/lists/#{list_id}/follow") |> json_response(200)
  end

  test "listas públicas de um perfil aparecem para visitantes", %{list_id: list_id} do
    visitor = Phoenix.ConnTest.build_conn()

    assert %{"data" => [%{"id" => ^list_id}]} =
             visitor |> get("/api/users/marina.lst/lists") |> json_response(200)
  end
end

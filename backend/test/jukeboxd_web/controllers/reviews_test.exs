defmodule JukeboxdWeb.ReviewsTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.rev",
    "email" => "marina.rev@email.com",
    "password" => "senha1234"
  }

  setup %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Teste"})
    album = Repo.insert!(%Album{title: "Disco Teste", artist_id: artist.id})
    %{conn: post(conn, "/api/auth/register", @params), album: album}
  end

  defp create_review(conn, album, body) do
    conn |> recycle() |> post("/api/albums/#{album.id}/reviews", %{"body" => body})
  end

  defp review_id!(conn, album) do
    %{"data" => %{"id" => id}} = conn |> create_review(album, "Disco ótimo") |> json_response(201)
    id
  end

  test "resenha publicada aparece na listagem pública do álbum", %{conn: conn, album: album} do
    id = review_id!(conn, album)
    visitor = Phoenix.ConnTest.build_conn()

    assert %{"data" => [%{"id" => ^id, "body" => "Disco ótimo"}]} =
             visitor |> get("/api/albums/#{album.id}/reviews") |> json_response(200)
  end

  test "resenha curta demais ou em branco devolve 422", %{conn: conn, album: album} do
    short = create_review(conn, album, "oi")
    assert %{"errors" => %{"body" => [_ | _]}} = json_response(short, 422)

    blank = create_review(conn, album, "     ")
    assert %{"errors" => %{"body" => [_ | _]}} = json_response(blank, 422)
  end

  test "resenha longa demais devolve 422", %{conn: conn, album: album} do
    long = create_review(conn, album, String.duplicate("a", 5001))
    assert %{"errors" => %{"body" => [_ | _]}} = json_response(long, 422)
  end

  test "álbum inexistente devolve 404 ao listar e ao publicar", %{conn: conn} do
    path = "/api/albums/#{Ecto.UUID.generate()}/reviews"
    assert conn |> recycle() |> get(path) |> json_response(404)
    assert conn |> recycle() |> post(path, %{"body" => "Resenha válida"}) |> json_response(404)
  end

  test "curtir e descurtir uma resenha", %{conn: conn, album: album} do
    id = review_id!(conn, album)

    assert conn |> recycle() |> put("/api/reviews/#{id}/like") |> json_response(200)
    assert conn |> recycle() |> delete("/api/reviews/#{id}/like") |> json_response(200)
  end

  test "comentar uma resenha e listar os comentários", %{conn: conn, album: album} do
    id = review_id!(conn, album)

    created = conn |> recycle() |> post("/api/reviews/#{id}/comments", %{"body" => "Concordo!"})
    assert %{"data" => %{"id" => comment_id}} = json_response(created, 201)

    assert %{"data" => [%{"id" => ^comment_id}]} =
             conn |> recycle() |> get("/api/reviews/#{id}/comments") |> json_response(200)
  end

  test "visitante não curte nem comenta (401)", %{conn: conn, album: album} do
    id = review_id!(conn, album)
    visitor = Phoenix.ConnTest.build_conn()

    assert visitor |> put("/api/reviews/#{id}/like") |> json_response(401)
    assert visitor |> post("/api/reviews/#{id}/comments", %{"body" => "Oi"}) |> json_response(401)
  end
end

defmodule JukeboxdWeb.ListCoverTest do
  use JukeboxdWeb.ConnCase, async: true

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.cov",
    "email" => "marina.cov@email.com",
    "password" => "senha1234"
  }

  setup %{conn: conn} do
    conn = post(conn, "/api/auth/register", @params)
    created = conn |> recycle() |> post("/api/lists", %{"title" => "Com capa"})
    %{"data" => %{"id" => list_id, "cover" => nil}} = json_response(created, 201)
    %{conn: conn, list_id: list_id}
  end

  defp upload(tmp_dir, name, bytes \\ <<137, 80, 78, 71, 13, 10, 26, 10>>) do
    path = Path.join(tmp_dir, name)
    File.write!(path, bytes <> name)
    %Plug.Upload{path: path, filename: name, content_type: "image/png"}
  end

  @tag :tmp_dir
  test "dono troca a capa, a antiga some e remover volta null", ctx do
    %{conn: conn, list_id: id, tmp_dir: tmp} = ctx

    %{"data" => %{"cover" => first}} =
      conn
      |> recycle()
      |> post("/api/lists/#{id}/cover", %{"cover" => upload(tmp, "a.png")})
      |> json_response(200)

    assert conn |> recycle() |> get(first) |> Map.get(:status) == 200

    %{"data" => %{"cover" => second}} =
      conn
      |> recycle()
      |> post("/api/lists/#{id}/cover", %{"cover" => upload(tmp, "b.png")})
      |> json_response(200)

    assert second != first
    assert conn |> recycle() |> get(first) |> Map.get(:status) == 404

    assert %{"data" => %{"cover" => ^second}} =
             conn |> recycle() |> get("/api/lists/#{id}") |> json_response(200)

    assert %{"data" => %{"cover" => nil}} =
             conn |> recycle() |> delete("/api/lists/#{id}/cover") |> json_response(200)

    assert conn |> recycle() |> get(second) |> Map.get(:status) == 404
  end

  @tag :tmp_dir
  test "tipo inválido e arquivo sem imagem dão 422", %{conn: conn, list_id: id, tmp_dir: tmp} do
    bad = upload(tmp, "x.txt", "texto")

    assert conn
           |> recycle()
           |> post("/api/lists/#{id}/cover", %{"cover" => bad})
           |> json_response(422)

    assert conn |> recycle() |> post("/api/lists/#{id}/cover", %{}) |> json_response(422)
  end

  @tag :tmp_dir
  test "outro usuário recebe 403 ao trocar ou remover", %{conn: conn, list_id: id, tmp_dir: tmp} do
    other =
      build_conn()
      |> post("/api/auth/register", %{
        @params
        | "handle" => "outro.cov",
          "email" => "outro.cov@email.com"
      })

    assert other
           |> recycle()
           |> post("/api/lists/#{id}/cover", %{"cover" => upload(tmp, "c.png")})
           |> json_response(403)

    assert other |> recycle() |> delete("/api/lists/#{id}/cover") |> json_response(403)

    assert %{"data" => %{"cover" => nil}} =
             conn |> recycle() |> get("/api/lists/#{id}") |> json_response(200)
  end
end

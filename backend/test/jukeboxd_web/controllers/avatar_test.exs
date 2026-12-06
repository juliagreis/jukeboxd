defmodule JukeboxdWeb.AvatarTest do
  use JukeboxdWeb.ConnCase, async: true

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.a",
    "email" => "marina@email.com",
    "password" => "senha123"
  }

  defp png_upload(tmp_dir, name) do
    path = Path.join(tmp_dir, name)
    File.write!(path, <<137, 80, 78, 71, 13, 10, 26, 10>> <> name)
    %Plug.Upload{path: path, filename: name, content_type: "image/png"}
  end

  @tag :tmp_dir
  test "avatar é gravado no banco, servido pela URL e o anterior é apagado", %{
    conn: conn,
    tmp_dir: tmp_dir
  } do
    conn = post(conn, "/api/auth/register", @params)

    %{"data" => %{"avatar" => first}} =
      conn
      |> recycle()
      |> post("/api/me/avatar", %{"avatar" => png_upload(tmp_dir, "a.png")})
      |> json_response(200)

    response = conn |> recycle() |> get(first)
    assert response.status == 200
    assert response.resp_body =~ "a.png"
    assert get_resp_header(response, "content-type") == ["image/png"]

    %{"data" => %{"avatar" => second}} =
      conn
      |> recycle()
      |> post("/api/me/avatar", %{"avatar" => png_upload(tmp_dir, "b.png")})
      |> json_response(200)

    assert second != first
    assert conn |> recycle() |> get(first) |> Map.get(:status) == 404
    assert conn |> recycle() |> get("/uploads/avatars/nao-existe.png") |> Map.get(:status) == 404
  end
end

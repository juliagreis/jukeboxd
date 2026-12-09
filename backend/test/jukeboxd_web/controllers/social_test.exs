defmodule JukeboxdWeb.SocialTest do
  use JukeboxdWeb.ConnCase, async: true

  defp signup(handle) do
    params = %{
      "name" => "Pessoa #{handle}",
      "handle" => handle,
      "email" => "#{handle}@email.com",
      "password" => "senha1234"
    }

    Phoenix.ConnTest.build_conn() |> post("/api/auth/register", params)
  end

  test "seguir aparece em seguidores e seguindo e pode ser desfeito" do
    ana = signup("ana.social")
    signup("beto.social")

    assert %{"data" => %{"following" => true}} =
             ana |> recycle() |> put("/api/users/beto.social/follow") |> json_response(200)

    visitor = Phoenix.ConnTest.build_conn()

    assert %{"data" => [%{"handle" => "@ana.social"}]} =
             visitor |> get("/api/users/beto.social/followers") |> json_response(200)

    assert %{"data" => [%{"handle" => "@beto.social"}]} =
             visitor |> get("/api/users/ana.social/following") |> json_response(200)

    assert %{"data" => %{"following" => false}} =
             ana |> recycle() |> delete("/api/users/beto.social/follow") |> json_response(200)

    assert %{"data" => []} =
             visitor |> get("/api/users/beto.social/followers") |> json_response(200)
  end

  test "seguir uma pessoa inexistente devolve 404" do
    ana = signup("ana.social2")
    assert ana |> recycle() |> put("/api/users/ninguem.aqui/follow") |> json_response(404)
  end

  test "visitante não segue ninguém (401)" do
    signup("beto.social2")
    visitor = Phoenix.ConnTest.build_conn()
    assert visitor |> put("/api/users/beto.social2/follow") |> json_response(401)
  end

  test "perfil público de quem não existe devolve 404" do
    assert Phoenix.ConnTest.build_conn() |> get("/api/users/ninguem.aqui") |> json_response(404)
  end
end

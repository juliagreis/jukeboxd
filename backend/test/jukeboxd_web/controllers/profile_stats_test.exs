defmodule JukeboxdWeb.ProfileStatsTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Accounts

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.a",
    "email" => "marina@email.com",
    "password" => "senha123"
  }

  defp register(conn), do: post(conn, "/api/auth/register", @params)

  test "PATCH /api/me sem avatarUrl preserva o avatar atual", %{conn: conn} do
    conn = register(conn)
    user = Accounts.get_user_by_handle("marina.a")
    {:ok, _} = Accounts.update_profile(user, %{"avatar_url" => "/uploads/avatars/foto.png"})

    conn = conn |> recycle() |> patch("/api/me", %{"name" => "Marina A.", "bio" => "Nova bio"})

    assert %{"data" => %{"avatar" => "/uploads/avatars/foto.png", "bio" => "Nova bio"}} =
             json_response(conn, 200)
  end

  test "PATCH /api/me com dados inválidos devolve 422 com erros por campo", %{conn: conn} do
    conn = register(conn)
    conn = conn |> recycle() |> patch("/api/me", %{"name" => "M", "handle" => "a b"})

    assert %{"errors" => %{"name" => [_ | _], "handle" => [_ | _]}} = json_response(conn, 422)
  end

  test "POST /api/me/avatar sem arquivo devolve 422 no campo avatar", %{conn: conn} do
    conn = register(conn)
    conn = conn |> recycle() |> post("/api/me/avatar", %{})

    assert %{"errors" => %{"avatar" => [_ | _]}} = json_response(conn, 422)
  end

  test "GET /api/me/stats aceita anos extremos sem erro", %{conn: conn} do
    conn = register(conn)

    for year <- ["9999", "1800", "abc"] do
      response = conn |> recycle() |> get("/api/me/stats", %{"year" => year})
      assert %{"data" => %{"listens" => 0}} = json_response(response, 200)
    end
  end
end

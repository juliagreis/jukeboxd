defmodule JukeboxdWeb.AuthControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.a",
    "email" => "marina@email.com",
    "password" => "senha123"
  }

  test "GET /api/health responde ok e confirma o banco", %{conn: conn} do
    conn = get(conn, "/api/health")
    assert %{"status" => "ok", "database" => "up"} = json_response(conn, 200)
  end

  test "cadastro inicia sessão e devolve usuário", %{conn: conn} do
    conn = post(conn, "/api/auth/register", @params)
    assert %{"user" => %{"handle" => "@marina.a"}} = json_response(conn, 201)
  end

  test "cadastro inválido devolve 422 com erros por campo", %{conn: conn} do
    conn = post(conn, "/api/auth/register", %{@params | "password" => "1"})
    assert %{"errors" => %{"password" => [_ | _]}} = json_response(conn, 422)
  end

  test "login + rota protegida com a sessão", %{conn: conn} do
    post(conn, "/api/auth/register", @params)

    login =
      post(conn, "/api/auth/login", %{"email" => "marina@email.com", "password" => "senha123"})

    assert %{"user" => _} = json_response(login, 200)

    me = login |> recycle() |> get("/api/auth/me")
    assert %{"user" => %{"email" => "marina@email.com"}} = json_response(me, 200)
  end

  test "login com senha errada devolve 401", %{conn: conn} do
    post(conn, "/api/auth/register", @params)
    conn = post(conn, "/api/auth/login", %{"email" => "marina@email.com", "password" => "errada"})
    assert %{"error" => _} = json_response(conn, 401)
  end

  test "rota protegida sem sessão devolve 401", %{conn: conn} do
    conn = get(conn, "/api/notifications")
    assert json_response(conn, 401)
  end

  test "GET /api/auth/me logado traz notificações não lidas e status do Spotify", %{conn: conn} do
    conn =
      post(conn, "/api/auth/register", %{
        "name" => "Marina Alves",
        "handle" => "marina.b",
        "email" => "marina.b@email.com",
        "password" => "senha123"
      })

    assert %{
             "unreadNotifications" => 0,
             "spotify" => %{"available" => false, "connected" => false}
           } =
             conn |> recycle() |> get("/api/auth/me") |> json_response(200)
  end

  test "GET /api/auth/me de visitante não traz os campos extras", %{conn: conn} do
    assert conn |> get("/api/auth/me") |> json_response(200) == %{"user" => nil}
  end

  test "GET /api/auth/me sem sessão devolve user nulo", %{conn: conn} do
    assert %{"user" => nil} = conn |> get("/api/auth/me") |> json_response(200)
  end
end

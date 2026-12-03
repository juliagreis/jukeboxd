defmodule JukeboxdWeb.UserControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  @params %{
    "name" => "Marina Alves",
    "handle" => "marina.a",
    "email" => "marina@email.com",
    "password" => "segredo-123"
  }

  test "GET /register mostra o formulário sem cabeçalho", %{conn: conn} do
    html = conn |> get(~p"/register") |> html_response(200)
    assert html =~ "Crie sua conta"
    refute html =~ "site-header"
    refute html =~ "bcrypt"
  end

  test "cadastro válido já entra na conta", %{conn: conn} do
    conn = post(conn, ~p"/register", user: @params)
    assert redirected_to(conn) == ~p"/"
    assert conn |> get(~p"/") |> html_response(200) =~ "Sair"
  end

  test "cadastro inválido devolve 422, mantém os dados e não devolve a senha", %{conn: conn} do
    conn = post(conn, ~p"/register", user: %{@params | "handle" => "a!"})
    html = html_response(conn, 422)
    assert html =~ "use de 3 a 20 letras"
    assert html =~ "marina@email.com"
    refute html =~ "segredo-123"
    refute get_session(conn, :user_id)
  end

  test "e-mail repetido devolve 422 sem a senha", %{conn: conn} do
    user_fixture(@params)
    html = conn |> post(~p"/register", user: @params) |> html_response(422)
    assert html =~ "já está em uso"
    refute html =~ "segredo-123"
  end

  test "parâmetros malformados devolvem 400", %{conn: conn} do
    for params <- [%{}, %{"user" => "x"}] do
      assert_error_sent 400, fn -> post(conn, ~p"/register", params) end
    end
  end

  test "quem está logado vai para o início", %{conn: conn} do
    conn = conn |> log_in(user_fixture()) |> get(~p"/register")
    assert redirected_to(conn) == ~p"/"
  end

  test "campo em formato errado dá 422, sem quebrar a página", %{conn: conn} do
    for field <- Map.keys(@params), bad <- [%{"a" => "x"}, ["x"], [%{"a" => "x"}]] do
      assert conn |> post(~p"/register", user: %{@params | field => bad}) |> html_response(422)
    end
  end
end

defmodule JukeboxdWeb.SessionControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias JukeboxdWeb.UserAuth

  setup do
    %{user: user_fixture(%{"email" => "marina@email.com", "password" => "segredo-123"})}
  end

  @valid %{"email" => "marina@email.com", "password" => "segredo-123"}

  test "GET /login mostra o formulário", %{conn: conn} do
    assert conn |> get(~p"/login") |> html_response(200) =~ "Bem-vindo de volta"
  end

  test "login certo renova a sessão e vai para o início", %{conn: conn, user: user} do
    conn =
      conn
      |> init_test_session(%{"antigo" => "x", "_csrf_token" => "antigo"})
      |> post(~p"/login", user: @valid)

    assert redirected_to(conn) == ~p"/"
    assert get_session(conn, :user_id) == user.id
    assert conn.private.plug_session_info == :renew
    refute get_session(conn, "antigo")
    refute get_session(conn, "_csrf_token") == "antigo"
  end

  test "login errado devolve 422, mantém o e-mail e não devolve a senha", %{conn: conn} do
    for email <- ["marina@email.com", "ninguem@email.com"] do
      conn = post(conn, ~p"/login", user: %{"email" => email, "password" => "errada-456"})
      html = html_response(conn, 422)
      assert html =~ "E-mail ou senha inválidos."
      assert html =~ email
      refute html =~ "errada-456"
      refute get_session(conn, :user_id)
    end
  end

  test "parâmetros malformados não quebram", %{conn: conn} do
    assert conn |> post(~p"/login", user: %{"email" => %{"a" => "b"}}) |> html_response(422)
    assert_error_sent 400, fn -> post(conn, ~p"/login", %{}) end
  end

  test "logout encerra a sessão", %{conn: conn, user: user} do
    conn = conn |> log_in(user) |> delete(~p"/logout")
    assert redirected_to(conn) == ~p"/"
    assert conn.private.plug_session_info == :drop
    assert conn |> get(~p"/") |> html_response(200) =~ "Entrar"
  end

  test "não existe logout por GET", %{conn: conn, user: user} do
    assert conn |> log_in(user) |> get("/logout") |> html_response(404)
  end

  test "quem está logado não vê nem envia o login", %{conn: conn, user: user} do
    assert conn |> log_in(user) |> get(~p"/login") |> redirected_to() == ~p"/"
    assert conn |> log_in(user) |> post(~p"/login", user: @valid) |> redirected_to() == ~p"/"
  end

  test "escrita sem token CSRF é recusada com 403", %{conn: conn, user: user} do
    # os testes pulam a checagem por padrão; aqui ela fica ligada
    conn = Plug.Conn.put_private(conn, :plug_skip_csrf_protection, false)

    assert_error_sent 403, fn -> post(conn, ~p"/login", user: @valid) end
    assert_error_sent 403, fn -> post(conn, ~p"/register", user: %{}) end
    assert_error_sent 403, fn -> conn |> log_in(user) |> delete(~p"/logout") end
  end

  describe "require_login" do
    defp browser(method, path) do
      build_conn(method, path)
      |> init_test_session(%{})
      |> Phoenix.Controller.fetch_flash()
      |> Plug.Conn.assign(:current_user, nil)
    end

    test "visitante vai ao login e volta à página depois", %{conn: conn} do
      blocked = :get |> browser("/stats?year=2024") |> UserAuth.require_login([])
      assert blocked.halted
      assert redirected_to(blocked) == ~p"/login"
      assert Phoenix.Flash.get(blocked.assigns.flash, :error) =~ "Entre"
      assert get_session(blocked, :return_to) == "/stats?year=2024"

      conn =
        conn |> init_test_session(return_to: "/stats?year=2024") |> post(~p"/login", user: @valid)

      assert redirected_to(conn) == "/stats?year=2024"
    end

    test "só guarda o caminho de GET e nunca outro site" do
      refute :post |> browser("/lists") |> UserAuth.require_login([]) |> get_session(:return_to)

      conn = %{browser(:get, "/") | request_path: "//evil.com/a", path_info: ["evil.com", "a"]}
      assert conn |> UserAuth.require_login([]) |> get_session(:return_to) == "/evil.com/a"
    end

    test "parâmetro return_to da URL é ignorado", %{conn: conn} do
      conn = post(conn, "/login?return_to=https://evil.com", user: @valid)
      assert redirected_to(conn) == ~p"/"
    end

    test "logado passa direto", %{user: user} do
      conn = :get |> browser("/x") |> Plug.Conn.assign(:current_user, user)
      assert UserAuth.require_login(conn, []) == conn
    end
  end
end

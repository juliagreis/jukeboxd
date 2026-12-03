defmodule JukeboxdWeb.PageControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  test "visitante vê Entrar e o convite para criar conta", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200)
    assert html =~ ~s(lang="pt-BR")
    assert html =~ "Entrar"
    assert html =~ "Criar conta grátis"
    refute html =~ "Sair"
  end

  test "quem está logado vê Sair e não vê o convite", %{conn: conn} do
    html = conn |> log_in(user_fixture()) |> get(~p"/") |> html_response(200)
    assert html =~ "Sair"
    refute html =~ "Criar conta grátis"
  end

  test "sessão de usuário que não existe mais vale como visitante", %{conn: conn} do
    conn = conn |> init_test_session(user_id: Ecto.UUID.generate()) |> get(~p"/")
    assert html_response(conn, 200) =~ "Entrar"
  end
end

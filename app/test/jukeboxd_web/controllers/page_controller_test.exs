defmodule JukeboxdWeb.PageControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Reviews

  test "visitante vê Entrar e o convite para criar conta", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200)
    assert html =~ ~s(lang="pt-BR")
    assert html =~ "Entrar"
    assert html =~ "Criar conta grátis"
    refute html =~ "Sair"
  end

  test "quem está logado vê Sair e não vê o convite", %{conn: conn} do
    user = user_fixture()
    html = conn |> log_in(user) |> get(~p"/") |> html_response(200)
    assert html =~ "Sair"
    refute html =~ "Criar conta grátis"
    # o avatar do cabeçalho leva ao perfil
    assert html =~ ~s(href="/@#{user.handle}")
  end

  test "sessão de usuário que não existe mais vale como visitante", %{conn: conn} do
    conn = conn |> init_test_session(user_id: Ecto.UUID.generate()) |> get(~p"/")
    assert html_response(conn, 200) =~ "Entrar"
  end

  test "banco vazio mostra os estados vazios", %{conn: conn} do
    html = conn |> get(~p"/") |> html_response(200)
    assert html =~ "Ainda não há resenhas."
    assert html =~ "Ainda não há álbuns avaliados."
  end

  test "mostra resenhas recentes e álbuns, escapando o texto", %{conn: conn} do
    user = user_fixture()
    album = album_fixture(%{title: "Disco Novo"})

    {:ok, _} =
      Reviews.create_review(user, album.id, %{"body" => "<script>x</script>", "rating" => 4})

    html = conn |> get(~p"/") |> html_response(200)
    assert html =~ "Disco Novo"
    assert html =~ "&lt;script&gt;x&lt;/script&gt;"
    refute html =~ "<script>x"
    refute html =~ user.email
  end
end

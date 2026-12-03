defmodule JukeboxdWeb.SettingsControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Accounts

  test "visitante vai ao login e volta depois", %{conn: conn} do
    conn = get(conn, ~p"/settings")
    assert redirected_to(conn) == ~p"/login"

    user = user_fixture(%{"email" => "volta@email.com"})

    conn =
      post(conn, ~p"/login", %{"user" => %{"email" => user.email, "password" => "senha123"}})

    assert redirected_to(conn) == ~p"/settings"
  end

  test "visitante não altera o perfil", %{conn: conn} do
    conn = put(conn, ~p"/settings", %{"user" => %{"name" => "Outro"}})
    assert redirected_to(conn) == ~p"/login"
  end

  test "mostra o formulário com os dados atuais, sem e-mail", %{conn: conn} do
    user = user_fixture(%{"name" => "Maria Souza"})
    html = conn |> log_in(user) |> get(~p"/settings") |> html_response(200)
    assert html =~ "Maria Souza"
    refute html =~ user.email
  end

  test "salva o perfil e vai para a página dele", %{conn: conn} do
    user = user_fixture()

    params = %{
      "name" => "Novo Nome",
      "handle" => "@Novo.Nome",
      "bio" => "Gosto de folk",
      "avatar_url" => "https://exemplo.com/foto.png"
    }

    conn = conn |> log_in(user) |> put(~p"/settings", %{"user" => params})
    assert redirected_to(conn) == ~p"/@novo.nome"
    assert Phoenix.Flash.get(conn.assigns.flash, :info) == "Perfil atualizado."
    assert %{name: "Novo Nome", handle: "novo.nome"} = Accounts.get_user(user.id)
  end

  test "recusa javascript: na foto com 422 e não grava", %{conn: conn} do
    user = user_fixture()

    params = %{
      "name" => user.name,
      "handle" => user.handle,
      "avatar_url" => "javascript:alert(1)"
    }

    html = conn |> log_in(user) |> put(~p"/settings", %{"user" => params}) |> html_response(422)
    assert html =~ "http:// ou https://"
    assert Accounts.get_user(user.id).avatar_url == nil
  end

  test "handle de outra pessoa dá 422", %{conn: conn} do
    other = user_fixture()
    user = user_fixture()
    params = %{"name" => user.name, "handle" => other.handle}

    html = conn |> log_in(user) |> put(~p"/settings", %{"user" => params}) |> html_response(422)
    assert html =~ "já está em uso"
  end

  test "e-mail e senha não mudam por aqui", %{conn: conn} do
    user = user_fixture()

    params = %{
      "name" => "Novo",
      "handle" => user.handle,
      "email" => "x@y.com",
      "password" => "outra123"
    }

    conn |> log_in(user) |> put(~p"/settings", %{"user" => params})
    assert Accounts.get_user(user.id).email == user.email
    assert {:ok, _} = Accounts.authenticate(user.email, "senha123")
  end

  test "campo em formato errado dá 422, sem quebrar a página", %{conn: conn} do
    conn = log_in(conn, user_fixture())

    for field <- ~w(name handle bio avatar_url), bad <- [%{"a" => "x"}, ["x"], [%{"a" => "x"}]] do
      assert conn |> put(~p"/settings", %{"user" => %{field => bad}}) |> html_response(422)
    end
  end
end

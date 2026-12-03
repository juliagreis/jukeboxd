defmodule JukeboxdWeb.ListControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Lists

  setup do
    user = user_fixture(%{"name" => "Dona da Lista"})
    album = album_fixture(%{title: "Disco na Lista"})

    {:ok, list} =
      Lists.create_list(user, %{"title" => "Minha <b>lista</b>", "description" => "d"})

    {:ok, _} = Lists.add_album(user, list.id, album.id)
    {:ok, user: user, list: list}
  end

  test "lista as listas de todos", %{conn: conn} do
    html = conn |> get(~p"/lists") |> html_response(200)
    assert html =~ "Minha &lt;b&gt;lista&lt;/b&gt;"
    assert html =~ "por Dona da Lista"
    assert html =~ "1 álbum"
  end

  test "?filter=mine sem login vai para o login", %{conn: conn} do
    conn = get(conn, ~p"/lists?#{[filter: "mine"]}")
    assert redirected_to(conn) == ~p"/login"
  end

  test "?filter=mine mostra só as listas de quem está logado", %{conn: conn, user: user} do
    outra = user_fixture()
    {:ok, _} = Lists.create_list(outra, %{"title" => "Lista Alheia"})

    html = conn |> log_in(user) |> get(~p"/lists?#{[filter: "mine"]}") |> html_response(200)
    assert html =~ "Minha &lt;b&gt;lista&lt;/b&gt;"
    refute html =~ "Lista Alheia"
  end

  test "?filter=mine sem listas mostra o estado vazio", %{conn: conn} do
    html =
      conn |> log_in(user_fixture()) |> get(~p"/lists?#{[filter: "mine"]}") |> html_response(200)

    assert html =~ "Você ainda não criou nenhuma lista."
  end

  test "filtro desconhecido vale como todas", %{conn: conn} do
    assert conn |> get("/lists?filter=zzz") |> html_response(200) =~ "Minha &lt;b&gt;"
    assert conn |> get("/lists?filter[]=x") |> html_response(200)
  end

  test "detalhe mostra dono, álbuns e escapa o texto", %{conn: conn, list: list, user: user} do
    html = conn |> get(~p"/lists/#{list.id}") |> html_response(200)
    assert html =~ "Disco na Lista"
    assert html =~ "Dona da Lista"
    assert html =~ "Minha &lt;b&gt;lista&lt;/b&gt;"
    refute html =~ user.email
    refute html =~ "Curtir"
  end

  test "id malformado ou inexistente dá 404", %{conn: conn} do
    assert conn |> get("/lists/abc") |> html_response(404)
    assert conn |> get(~p"/lists/#{Ecto.UUID.generate()}") |> html_response(404)
  end
end

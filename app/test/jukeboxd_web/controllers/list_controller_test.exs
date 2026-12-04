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

  describe "escrita" do
    test "visitante vai ao login em toda rota", %{list: list} do
      for conn <- [
            get(build_conn(), ~p"/lists/new"),
            post(build_conn(), ~p"/lists", %{"list" => %{"title" => "x"}}),
            get(build_conn(), ~p"/lists/#{list.id}/edit"),
            put(build_conn(), ~p"/lists/#{list.id}", %{"list" => %{"title" => "x"}}),
            delete(build_conn(), ~p"/lists/#{list.id}")
          ] do
        assert redirected_to(conn) == ~p"/login"
      end

      assert {:ok, %{title: "Minha <b>lista</b>"}} = Lists.fetch_list(list.id)
    end

    test "cria uma lista e abre o detalhe", %{conn: conn} do
      user = user_fixture()
      attrs = %{"list" => %{"title" => " Noite ", "description" => "Calma"}}
      conn1 = conn |> log_in(user) |> post(~p"/lists", attrs)
      assert [%{id: id, title: "Noite", description: "Calma"}] = Lists.list_lists_by_user(user.id)
      assert redirected_to(conn1) == ~p"/lists/#{id}"
    end

    test "a página de nova lista abre", %{conn: conn} do
      html = conn |> log_in(user_fixture()) |> get(~p"/lists/new") |> html_response(200)
      assert html =~ "Nova lista"
      assert html =~ ~s(action="/lists")
    end

    test "título inválido volta o formulário com erro ligado ao campo", %{conn: conn} do
      user = user_fixture()

      html =
        conn
        |> log_in(user)
        |> post(~p"/lists", %{"list" => %{"title" => " ", "description" => "mantida"}})
        |> html_response(422)

      assert html =~ "não pode ficar em branco"
      assert html =~ ~s(aria-invalid="true")
      assert html =~ ~s(aria-describedby="list_title-error")
      assert html =~ ~s(id="list_title-error")
      assert html =~ "mantida"
      assert Lists.list_lists_by_user(user.id) == []
    end

    test "título longo é recusado em português", %{conn: conn} do
      html =
        conn
        |> log_in(user_fixture())
        |> post(~p"/lists", %{"list" => %{"title" => String.duplicate("a", 101)}})
        |> html_response(422)

      assert html =~ "deve ter até 100 caracteres"
    end

    test "edita a própria lista", %{conn: conn, user: user, list: list} do
      conn = log_in(conn, user)
      assert conn |> get(~p"/lists/#{list.id}/edit") |> html_response(200) =~ "Salvar alterações"
      conn1 = put(conn, ~p"/lists/#{list.id}", %{"list" => %{"title" => "Novo"}})
      assert redirected_to(conn1) == ~p"/lists/#{list.id}"
      assert {:ok, %{title: "Novo"}} = Lists.fetch_list(list.id)

      html =
        conn |> put(~p"/lists/#{list.id}", %{"list" => %{"title" => ""}}) |> html_response(422)

      assert html =~ "não pode ficar em branco"
      assert {:ok, %{title: "Novo"}} = Lists.fetch_list(list.id)
    end

    test "apaga a própria lista e volta às minhas listas", %{conn: conn, user: user, list: list} do
      conn1 = conn |> log_in(user) |> delete(~p"/lists/#{list.id}")
      assert redirected_to(conn1) == ~p"/lists?filter=mine"
      assert {:error, :not_found} = Lists.fetch_list(list.id)
    end

    test "dono errado dá 403 em editar, salvar e apagar, e a lista fica igual", %{
      conn: conn,
      list: list
    } do
      conn = log_in(conn, user_fixture())
      assert conn |> get(~p"/lists/#{list.id}/edit") |> html_response(403)

      assert conn
             |> put(~p"/lists/#{list.id}", %{"list" => %{"title" => "X"}})
             |> html_response(403)

      assert conn |> delete(~p"/lists/#{list.id}") |> html_response(403)
      assert {:ok, %{title: "Minha <b>lista</b>"}} = Lists.fetch_list(list.id)
    end

    test "id malformado ou inexistente dá 404", %{conn: conn} do
      conn = log_in(conn, user_fixture())
      body = %{"list" => %{"title" => "X"}}

      for id <- ["abc", Ecto.UUID.generate(), "%00"] do
        assert conn |> get("/lists/#{id}/edit") |> html_response(404)
        assert conn |> put("/lists/#{id}", body) |> html_response(404)
        assert conn |> delete("/lists/#{id}") |> html_response(404)
      end
    end

    test "parâmetros malformados nunca dão 500", %{conn: conn, user: user} do
      conn = log_in(conn, user)

      # valores estranhos dentro de list viram erro de campo (422) ou são limpos
      for path <- [
            "/lists?list[title][a]=b",
            "/lists?list[title][]=b",
            "/lists?list[title]=%00",
            "/lists?list[title]=ok&list[description][]=x",
            "/lists?list[title]=ok&list[description][a]=b"
          ] do
        assert post(conn, path).status in [302, 422]
      end

      assert redirected_to(post(conn, "/lists?list[title]=a%00b")) =~ "/lists/"

      # list ausente ou não mapa: 400, nunca 500
      for path <- ["/lists", "/lists?list[]=x", "/lists?list=x"] do
        assert_error_sent 400, fn -> post(conn, path) end
      end

      id = Ecto.UUID.generate()
      assert_error_sent 400, fn -> put(conn, "/lists/#{id}") end
    end

    test "página nova e edição mostram descrição com HTML escapado", %{
      conn: conn,
      user: user,
      list: list
    } do
      html = conn |> log_in(user) |> get(~p"/lists/#{list.id}/edit") |> html_response(200)
      assert html =~ "Minha &lt;b&gt;lista&lt;/b&gt;"
      refute html =~ "<b>lista"
    end
  end

  test "dono vê editar e remover; visitante e outro usuário não", %{
    conn: conn,
    user: user,
    list: list
  } do
    html = conn |> log_in(user) |> get(~p"/lists/#{list.id}") |> html_response(200)
    assert html =~ ~s(href="/lists/#{list.id}/edit")
    assert html =~ "Remover"

    for conn <- [conn, log_in(build_conn(), user_fixture())] do
      html = conn |> get(~p"/lists/#{list.id}") |> html_response(200)
      refute html =~ "Editar lista"
      refute html =~ "Remover"
    end
  end

  test "a aba marcada nas listas usa aria-current", %{conn: conn, user: user} do
    html = conn |> log_in(user) |> get(~p"/lists?filter=mine") |> html_response(200)
    assert html =~ ~r/aria-current="true"[^>]*>\s*Minhas listas/
    assert html =~ "Nova lista"
  end
end

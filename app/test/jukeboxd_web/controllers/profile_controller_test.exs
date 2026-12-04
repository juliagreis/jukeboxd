defmodule JukeboxdWeb.ProfileControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.{Library, Reviews, Social}

  setup do
    user = user_fixture(%{"name" => "Marina", "handle" => "marina.a"})
    album = album_fixture(%{title: "Disco de Vidro"})
    {:ok, user: user, album: album}
  end

  test "mostra o perfil sem o e-mail", %{conn: conn, user: user} do
    html = conn |> get(~p"/@#{user.handle}") |> html_response(200)
    assert html =~ "Marina"
    assert html =~ "@marina.a"
    assert html =~ "Nenhuma escuta registrada ainda."
    refute html =~ user.email
  end

  test "o handle aceita maiúsculas", %{conn: conn} do
    assert conn |> get("/@MARINA.A") |> html_response(200) =~ "Marina"
  end

  test "abas: diário, resenhas, favoritos e listas", %{conn: conn, user: user, album: album} do
    {:ok, _} = Library.log_entry(user, album.id, %{})
    {:ok, _} = Reviews.create_review(user, album.id, %{"body" => "<i>boa</i>", "rating" => 4})
    {:ok, _} = Library.add_favorite(user, album.id)

    assert conn |> get(~p"/@#{user.handle}") |> html_response(200) =~ "Disco de Vidro"

    html = conn |> get(~p"/@#{user.handle}?#{[tab: "reviews"]}") |> html_response(200)
    assert html =~ "&lt;i&gt;boa&lt;/i&gt;"

    assert conn |> get(~p"/@#{user.handle}?#{[tab: "favorites"]}") |> html_response(200) =~
             "Disco de Vidro"

    assert conn |> get(~p"/@#{user.handle}?#{[tab: "lists"]}") |> html_response(200) =~
             "Nenhuma lista criada ainda."
  end

  test "aba desconhecida cai no diário", %{conn: conn, user: user} do
    html = conn |> get(~p"/@#{user.handle}?#{[tab: "zzz"]}") |> html_response(200)
    assert html =~ "Nenhuma escuta registrada ainda."
    assert conn |> get(~p"/@#{user.handle}?tab[]=x") |> html_response(200)
  end

  test "handle inexistente ou fora do formato dá 404", %{conn: conn} do
    assert conn |> get("/@naoexiste") |> html_response(404)
    assert conn |> get("/@a%00b") |> html_response(404)
    assert conn |> get("/@%25") |> html_response(404)
  end

  test "só o dono do perfil vê Ver estatísticas e Editar perfil", %{conn: conn, user: user} do
    html = conn |> log_in(user) |> get(~p"/@#{user.handle}") |> html_response(200)
    assert html =~ ~s(href="/stats")
    assert html =~ "Ver estatísticas"

    for conn <- [conn, log_in(build_conn(), user_fixture())] do
      html = conn |> get(~p"/@#{user.handle}") |> html_response(200)
      refute html =~ "Ver estatísticas"
    end
  end

  describe "seguidores" do
    test "visitante vê os contadores e o convite para entrar", %{conn: conn, user: user} do
      html = conn |> get(~p"/@#{user.handle}") |> html_response(200)
      assert html =~ ~s(href="/@marina.a/followers")
      assert html =~ ~s(href="/@marina.a/following")
      assert html =~ "Entre para seguir"
      assert html =~ ~s(href="/login")
    end

    test "logado vê Seguir e depois Deixar de seguir em perfil alheio", %{conn: conn, user: user} do
      me = user_fixture()
      html = conn |> log_in(me) |> get(~p"/@#{user.handle}") |> html_response(200)
      assert html =~ "Seguir"
      assert html =~ ~s(action="/@marina.a/follow")
      refute html =~ "Deixar de seguir"
      refute html =~ "Entre para seguir"

      {:ok, _} = Social.follow(me, user.handle)
      html = conn |> log_in(me) |> get(~p"/@#{user.handle}") |> html_response(200)
      assert html =~ "Deixar de seguir"
    end

    test "no próprio perfil não há botão de seguir", %{conn: conn, user: user} do
      html = conn |> log_in(user) |> get(~p"/@#{user.handle}") |> html_response(200)
      refute html =~ ~s(/follow")
      refute html =~ "Entre para seguir"
      assert html =~ "Editar perfil"
    end

    test "listas públicas de seguidores e seguindo", %{conn: conn, user: user} do
      fa = user_fixture(%{"name" => "Fã Um"})
      {:ok, _} = Social.follow(fa, user.handle)
      {:ok, _} = Social.follow(user, fa.handle)

      html = conn |> get(~p"/@#{user.handle}/followers") |> html_response(200)
      assert html =~ "Fã Um"
      refute html =~ fa.email
      assert conn |> get(~p"/@#{user.handle}/following") |> html_response(200) =~ "Fã Um"
      assert conn |> get(~p"/@#{fa.handle}/followers") |> html_response(200) =~ "Marina"
    end

    test "listas vazias mostram o estado vazio", %{conn: conn, user: user} do
      assert conn |> get(~p"/@#{user.handle}/followers") |> html_response(200) =~
               "Ninguém segue Marina ainda."

      assert conn |> get(~p"/@#{user.handle}/following") |> html_response(200) =~
               "Marina ainda não segue ninguém."
    end

    test "handle inexistente ou malformado dá 404", %{conn: conn} do
      for path <- ["/@nao.existe/followers", "/@x/following", "/@%25%25/followers"] do
        assert conn |> get(path) |> html_response(404)
      end
    end
  end
end

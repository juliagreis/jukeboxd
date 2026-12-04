defmodule JukeboxdWeb.FollowControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Social

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, user: user, other: user_fixture(%{"name" => "Bia Nunes"}), conn: log_in(conn, user)}
  end

  test "seguir e deixar de seguir voltam ao perfil", %{conn: conn, user: user, other: other} do
    conn = put(conn, ~p"/@#{other.handle}/follow")
    assert redirected_to(conn) == ~p"/@#{other.handle}"
    assert Phoenix.Flash.get(conn.assigns.flash, :info) =~ "Agora você segue Bia Nunes"
    assert Social.following?(user.id, other.id)

    conn = delete(recycle(conn), ~p"/@#{other.handle}/follow")
    assert redirected_to(conn) == ~p"/@#{other.handle}"
    refute Social.following?(user.id, other.id)
  end

  test "seguir a si mesmo dá erro no flash", %{conn: conn, user: user} do
    conn = put(conn, ~p"/@#{user.handle}/follow")
    assert redirected_to(conn) == ~p"/@#{user.handle}"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "si mesmo"
    assert Social.counts(user.id) == %{followers: 0, following: 0}
  end

  test "handle inexistente ou malformado dá 404", %{conn: conn} do
    assert conn |> put("/@ninguem.aqui/follow") |> html_response(404)
    assert conn |> delete("/@x/follow") |> html_response(404)
    assert conn |> put("/@%25%25/follow") |> html_response(404)
    assert conn |> put("/@" <> String.duplicate("a", 300) <> "/follow") |> html_response(404)
  end

  test "visitante vai para o login" do
    conn = build_conn()
    assert conn |> put("/@alguem/follow") |> redirected_to() == ~p"/login"
    assert conn |> delete("/@alguem/follow") |> redirected_to() == ~p"/login"
    assert conn |> get("/feed") |> redirected_to() == ~p"/login"
  end

  test "sem token CSRF a escrita é recusada", %{user: user, other: other} do
    conn =
      build_conn()
      |> init_test_session(user_id: user.id)
      |> Plug.Conn.put_private(:plug_skip_csrf_protection, false)

    assert_error_sent 403, fn -> put(conn, ~p"/@#{other.handle}/follow") end
    refute Social.following?(user.id, other.id)
  end
end

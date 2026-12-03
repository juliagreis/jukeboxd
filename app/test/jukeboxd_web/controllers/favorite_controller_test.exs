defmodule JukeboxdWeb.FavoriteControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Library

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, album: album_fixture(), user: user, conn: log_in(conn, user)}
  end

  test "visitante vai ao login", %{album: album} do
    assert redirected_to(put(build_conn(), ~p"/albums/#{album.id}/favorite")) == ~p"/login"
    assert redirected_to(delete(build_conn(), ~p"/albums/#{album.id}/favorite")) == ~p"/login"
  end

  test "favoritar duas vezes não duplica; desfavoritar remove", %{
    conn: conn,
    album: album,
    user: user
  } do
    conn1 = put(conn, ~p"/albums/#{album.id}/favorite")
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"
    put(conn, ~p"/albums/#{album.id}/favorite")
    assert [_] = Library.list_favorites(user.id)
    assert Library.favorited?(user.id, album.id)

    delete(conn, ~p"/albums/#{album.id}/favorite")
    refute Library.favorited?(user.id, album.id)
    # remover de novo não dá erro
    assert redirected_to(delete(conn, ~p"/albums/#{album.id}/favorite")) ==
             ~p"/albums/#{album.id}"
  end

  test "álbum inexistente dá 404", %{conn: conn} do
    assert conn |> put(~p"/albums/#{Ecto.UUID.generate()}/favorite") |> html_response(404)
    assert conn |> delete("/albums/abc/favorite") |> html_response(404)
  end
end

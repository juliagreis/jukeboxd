defmodule JukeboxdWeb.ListItemControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Lists

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, list} = Lists.create_list(user, %{"title" => "Minha lista"})
    {:ok, user: user, list: list, album: album_fixture(), conn: log_in(conn, user)}
  end

  defp items(list), do: Enum.map(elem(Lists.fetch_list(list.id), 1).items, & &1.album_id)

  test "visitante vai ao login", %{list: list, album: album} do
    conn = post(build_conn(), ~p"/albums/#{album.id}/list-items", %{"list_id" => list.id})
    assert redirected_to(conn) == ~p"/login"
    conn = delete(build_conn(), ~p"/lists/#{list.id}/items/#{album.id}")
    assert redirected_to(conn) == ~p"/login"
    assert items(list) == []
  end

  test "adiciona o álbum e repetir não duplica", %{conn: conn, list: list, album: album} do
    path = ~p"/albums/#{album.id}/list-items"
    conn1 = post(conn, path, %{"list_id" => list.id})
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"
    assert Phoenix.Flash.get(conn1.assigns.flash, :info) =~ "Minha lista"
    conn2 = post(conn, path, %{"list_id" => list.id})
    assert redirected_to(conn2) == ~p"/albums/#{album.id}"
    assert items(list) == [album.id]
  end

  test "lista de outra pessoa dá 403 e nada muda", %{conn: conn, album: album} do
    outra = user_fixture()
    {:ok, alheia} = Lists.create_list(outra, %{"title" => "Alheia"})

    assert conn
           |> post(~p"/albums/#{album.id}/list-items", %{"list_id" => alheia.id})
           |> html_response(403)

    {:ok, _} = Lists.add_album(outra, alheia.id, album.id)
    assert conn |> delete(~p"/lists/#{alheia.id}/items/#{album.id}") |> html_response(403)
    assert items(alheia) == [album.id]
  end

  test "lista ou álbum inexistente dá 404", %{conn: conn, list: list, album: album} do
    ghost = Ecto.UUID.generate()

    assert conn
           |> post(~p"/albums/#{album.id}/list-items", %{"list_id" => ghost})
           |> html_response(404)

    assert conn
           |> post(~p"/albums/#{album.id}/list-items", %{"list_id" => "abc"})
           |> html_response(404)

    assert conn
           |> post(~p"/albums/#{ghost}/list-items", %{"list_id" => list.id})
           |> html_response(404)

    assert conn |> post(~p"/albums/abc/list-items", %{"list_id" => list.id}) |> html_response(404)
    assert conn |> delete(~p"/lists/#{ghost}/items/#{album.id}") |> html_response(404)
    assert conn |> delete(~p"/lists/#{list.id}/items/#{ghost}") |> html_response(404)
    assert items(list) == []
  end

  test "list_id ausente, vazio, lista ou mapa avisa e volta ao álbum", %{
    conn: conn,
    list: list,
    album: album
  } do
    path = ~p"/albums/#{album.id}/list-items"

    for query <- ["", "?list_id=", "?list_id[]=#{list.id}", "?list_id[a]=b", "?list_id=%00"] do
      conn1 = post(conn, path <> query)
      assert conn1.status == 302 or conn1.status == 404
      assert items(list) == []
    end

    conn2 = post(conn, path)
    assert redirected_to(conn2) == ~p"/albums/#{album.id}"
    assert Phoenix.Flash.get(conn2.assigns.flash, :error) == "Escolha uma lista."
  end

  test "remove o álbum e volta à lista", %{conn: conn, user: user, list: list, album: album} do
    {:ok, _} = Lists.add_album(user, list.id, album.id)
    conn1 = delete(conn, ~p"/lists/#{list.id}/items/#{album.id}")
    assert redirected_to(conn1) == ~p"/lists/#{list.id}"
    assert items(list) == []
    # remover de novo é inofensivo
    assert redirected_to(delete(conn, ~p"/lists/#{list.id}/items/#{album.id}")) ==
             ~p"/lists/#{list.id}"
  end
end

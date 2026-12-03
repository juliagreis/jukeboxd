defmodule JukeboxdWeb.DiaryControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Library

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, album: album_fixture(), user: user, conn: log_in(conn, user)}
  end

  defp diary(attrs), do: %{"diary" => attrs}

  test "visitante vai ao login", %{album: album} do
    conn = post(build_conn(), ~p"/albums/#{album.id}/diary", diary(%{"note" => "x"}))
    assert redirected_to(conn) == ~p"/login"
    assert redirected_to(delete(build_conn(), ~p"/diary/#{Ecto.UUID.generate()}")) == ~p"/login"
  end

  test "registra escuta com data e anotação", %{conn: conn, album: album, user: user} do
    attrs = diary(%{"listened_on" => "2025-03-10", "note" => "Ótimo para a estrada"})
    conn1 = post(conn, ~p"/albums/#{album.id}/diary", attrs)
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"

    assert [%{entry: %{listened_on: ~D[2025-03-10], note: "Ótimo para a estrada"}}] =
             Library.list_diary(user.id)
  end

  test "sem data usa hoje, e reescutar cria outra linha", %{conn: conn, album: album, user: user} do
    post(conn, ~p"/albums/#{album.id}/diary", diary(%{"listened_on" => "", "note" => ""}))
    post(conn, ~p"/albums/#{album.id}/diary", diary(%{}))
    assert [%{entry: %{listened_on: d}}, _] = Library.list_diary(user.id)
    assert d == Library.today()
  end

  test "data futura ou inválida avisa e não grava", %{conn: conn, album: album, user: user} do
    future = Date.to_iso8601(Date.add(Library.today(), 1))

    for date <- [future, "2025-02-31", "abc"] do
      conn1 = post(conn, ~p"/albums/#{album.id}/diary", diary(%{"listened_on" => date}))
      assert redirected_to(conn1) == ~p"/albums/#{album.id}"
      assert Phoenix.Flash.get(conn1.assigns.flash, :error) =~ "A data"
    end

    conn2 =
      post(conn, ~p"/albums/#{album.id}/diary", diary(%{"note" => String.duplicate("a", 1001)}))

    assert Phoenix.Flash.get(conn2.assigns.flash, :error) =~ "A anotação"
    assert Library.list_diary(user.id) == []
  end

  test "remove a própria escuta e volta ao diário", %{conn: conn, album: album, user: user} do
    {:ok, %{entry: entry}} = Library.log_entry(user, album.id, %{"note" => "x"})
    conn1 = delete(conn, ~p"/diary/#{entry.id}")
    assert redirected_to(conn1) == ~p"/@#{user.handle}?tab=diary"
    assert Library.list_diary(user.id) == []
  end

  test "escuta de outra pessoa dá 403 e continua lá; inexistente dá 404", %{
    conn: conn,
    album: album
  } do
    other = user_fixture()
    {:ok, %{entry: entry}} = Library.log_entry(other, album.id, %{"note" => "x"})
    assert conn |> delete(~p"/diary/#{entry.id}") |> html_response(403)
    assert [_] = Library.list_diary(other.id)
    assert conn |> delete(~p"/diary/#{Ecto.UUID.generate()}") |> html_response(404)
    assert conn |> delete("/diary/abc") |> html_response(404)
  end
end

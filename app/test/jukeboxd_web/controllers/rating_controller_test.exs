defmodule JukeboxdWeb.RatingControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.{Catalog, Reviews}

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, album: album_fixture(), user: user, conn: log_in(conn, user)}
  end

  defp album_stats(album) do
    {:ok, a} = Catalog.fetch_album(album.id)
    {a.rating_avg, a.ratings_count}
  end

  test "visitante vai ao login e nada muda", %{album: album} do
    conn = build_conn()

    assert redirected_to(put(conn, ~p"/albums/#{album.id}/rating", %{"rating" => "4"})) ==
             ~p"/login"

    assert redirected_to(delete(conn, ~p"/albums/#{album.id}/rating")) == ~p"/login"
    assert album_stats(album) == {0.0, 0}
  end

  test "cria, troca e remove a nota", %{conn: conn, album: album, user: user} do
    conn1 = put(conn, ~p"/albums/#{album.id}/rating", %{"rating" => "4.5"})
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"
    assert Reviews.get_user_rating_value(user.id, album.id) == 4.5
    assert album_stats(album) == {4.5, 1}

    put(conn, ~p"/albums/#{album.id}/rating", %{"rating" => "2"})
    assert Reviews.get_user_rating_value(user.id, album.id) == 2.0
    assert album_stats(album) == {2.0, 1}

    conn3 = delete(conn, ~p"/albums/#{album.id}/rating")
    assert redirected_to(conn3) == ~p"/albums/#{album.id}"
    assert Reviews.get_user_rating_value(user.id, album.id) == nil
    assert album_stats(album) == {0.0, 0}
  end

  test "nota inválida ou ausente avisa e não grava", %{conn: conn, album: album, user: user} do
    for params <- [%{"rating" => "6"}, %{"rating" => "0.3"}, %{"rating" => "abc"}, %{}] do
      conn1 = put(conn, ~p"/albums/#{album.id}/rating", params)
      assert redirected_to(conn1) == ~p"/albums/#{album.id}"
      assert Phoenix.Flash.get(conn1.assigns.flash, :error) =~ "0,5 a 5"
    end

    assert Reviews.get_user_rating_value(user.id, album.id) == nil
  end

  test "remover a nota de quem tem resenha explica e mantém tudo", %{
    conn: conn,
    album: album,
    user: user
  } do
    {:ok, _} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})

    conn1 = delete(conn, ~p"/albums/#{album.id}/rating")
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"
    assert Phoenix.Flash.get(conn1.assigns.flash, :error) =~ "Apague sua resenha"
    assert Reviews.get_user_rating_value(user.id, album.id) == 4.0
    assert album_stats(album) == {4.0, 1}
  end

  test "álbum inexistente ou malformado dá 404", %{conn: conn} do
    assert conn |> put("/albums/abc/rating", %{"rating" => "4"}) |> html_response(404)
    assert conn |> delete(~p"/albums/#{Ecto.UUID.generate()}/rating") |> html_response(404)
  end
end

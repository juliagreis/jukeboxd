defmodule JukeboxdWeb.ReviewControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.{Catalog, Reviews}

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, album: album_fixture(), user: user, conn: log_in(conn, user)}
  end

  defp review_params(body, rating), do: %{"review" => %{"body" => body, "rating" => rating}}

  test "visitante vai ao login em toda rota", %{album: album, user: user} do
    {:ok, item} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})
    id = item.review.id
    conn = build_conn()

    assert redirected_to(get(conn, ~p"/albums/#{album.id}/reviews/new")) == ~p"/login"

    assert redirected_to(post(conn, ~p"/albums/#{album.id}/reviews", review_params("Texto", "3"))) ==
             ~p"/login"

    assert redirected_to(get(conn, ~p"/reviews/#{id}/edit")) == ~p"/login"
    assert redirected_to(put(conn, ~p"/reviews/#{id}", review_params("Texto", "3"))) == ~p"/login"
    assert redirected_to(delete(conn, ~p"/reviews/#{id}")) == ~p"/login"
    assert Reviews.count_reviews(album.id) == 1
  end

  test "cria resenha e nota juntas", %{conn: conn, album: album, user: user} do
    html = conn |> get(~p"/albums/#{album.id}/reviews/new") |> html_response(200)
    assert html =~ "Publicar resenha"

    conn1 = post(conn, ~p"/albums/#{album.id}/reviews", review_params("Disco ótimo", "4.5"))
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"
    assert Reviews.count_reviews(album.id) == 1
    assert Reviews.get_user_rating_value(user.id, album.id) == 4.5
    assert {:ok, %{rating_avg: 4.5, ratings_count: 1}} = Catalog.fetch_album(album.id)
  end

  test "nota inválida ou texto curto dá 422 e não salva nada", %{
    conn: conn,
    album: album,
    user: user
  } do
    for params <- [
          review_params("Disco ótimo", "9"),
          review_params("Disco ótimo", ""),
          review_params("a", "4")
        ] do
      conn |> post(~p"/albums/#{album.id}/reviews", params) |> html_response(422)
    end

    html =
      conn
      |> post(~p"/albums/#{album.id}/reviews", review_params("Disco ótimo", "9"))
      |> html_response(422)

    assert html =~ "Disco ótimo"
    assert Reviews.count_reviews(album.id) == 0
    assert Reviews.get_user_rating_value(user.id, album.id) == nil
  end

  test "quem já tem resenha vai para a edição", %{conn: conn, album: album, user: user} do
    {:ok, item} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})
    conn1 = get(conn, ~p"/albums/#{album.id}/reviews/new")
    assert redirected_to(conn1) == ~p"/reviews/#{item.review.id}/edit"
  end

  test "segunda resenha pelo POST dá 422 com aviso", %{conn: conn, album: album, user: user} do
    {:ok, _} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})

    html =
      conn
      |> post(~p"/albums/#{album.id}/reviews", review_params("Outra", "2"))
      |> html_response(422)

    assert html =~ "já escreveu uma resenha"
    assert Reviews.count_reviews(album.id) == 1
  end

  test "edita texto e nota; a edição mostra a nota atual", %{conn: conn, album: album, user: user} do
    {:ok, item} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})
    id = item.review.id

    html = conn |> get(~p"/reviews/#{id}/edit") |> html_response(200)
    assert html =~ "Muito bom"
    assert html =~ ~r/value="4\.0"[^>]*checked/

    conn1 = put(conn, ~p"/reviews/#{id}", review_params("Mudei de ideia", "2"))
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"
    assert [%{review: %{body: "Mudei de ideia"}, rating: 2.0}] = Reviews.list_reviews(album.id)
    assert {:ok, %{rating_avg: 2.0}} = Catalog.fetch_album(album.id)
  end

  test "editar com texto vazio dá 422", %{conn: conn, album: album, user: user} do
    {:ok, item} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})

    html =
      conn |> put(~p"/reviews/#{item.review.id}", review_params("", "4")) |> html_response(422)

    assert html =~ "escreva sua resenha"
    assert [%{review: %{body: "Muito bom"}}] = Reviews.list_reviews(album.id)
  end

  test "apagar a resenha mantém a nota", %{conn: conn, album: album, user: user} do
    {:ok, item} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})
    conn1 = delete(conn, ~p"/reviews/#{item.review.id}")
    assert redirected_to(conn1) == ~p"/albums/#{album.id}"
    assert Reviews.count_reviews(album.id) == 0
    assert Reviews.get_user_rating_value(user.id, album.id) == 4.0
  end

  test "resenha de outra pessoa dá 403 e o banco não muda", %{conn: conn, album: album} do
    other = user_fixture()
    {:ok, item} = Reviews.create_review(other, album.id, %{"body" => "Do outro", "rating" => 5})
    id = item.review.id

    assert conn |> get(~p"/reviews/#{id}/edit") |> html_response(403)
    assert conn |> put(~p"/reviews/#{id}", review_params("Invadido", "1")) |> html_response(403)
    assert conn |> delete(~p"/reviews/#{id}") |> html_response(403)
    assert [%{review: %{body: "Do outro"}, rating: 5.0}] = Reviews.list_reviews(album.id)
  end

  test "id inexistente ou malformado dá 404", %{conn: conn} do
    assert conn |> get("/reviews/abc/edit") |> html_response(404)
    assert conn |> delete(~p"/reviews/#{Ecto.UUID.generate()}") |> html_response(404)
    assert conn |> get(~p"/albums/#{Ecto.UUID.generate()}/reviews/new") |> html_response(404)
  end

  test "campo em formato errado dá 422, sem quebrar a página", %{
    conn: conn,
    album: album,
    user: user
  } do
    for bad <- [%{"a" => "x"}, ["x"], [%{"a" => "x"}]],
        params <- [review_params(bad, "4"), review_params("Texto bom", bad)] do
      assert conn |> post(~p"/albums/#{album.id}/reviews", params) |> html_response(422)
    end

    assert Reviews.count_reviews(album.id) == 0

    {:ok, item} = Reviews.create_review(user, album.id, %{"body" => "Muito bom", "rating" => 4})

    for params <- [review_params(%{"a" => "x"}, "4"), review_params("Texto", %{"a" => "x"})] do
      assert conn |> put(~p"/reviews/#{item.review.id}", params) |> html_response(422)
    end
  end
end

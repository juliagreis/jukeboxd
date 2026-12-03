defmodule Jukeboxd.ReviewsTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.{Catalog, Repo, Reviews}
  alias Jukeboxd.Reviews.{Rating, Review}

  setup do
    %{user: user_fixture(), album: album_fixture()}
  end

  defp stats(album) do
    {:ok, album} = Catalog.fetch_album(album.id)
    {album.rating_avg, album.ratings_count}
  end

  describe "notas" do
    test "cria, troca e remove recalculando a média", %{user: user, album: album} do
      assert {:ok, %{value: 4.5}} = Reviews.rate_album(user, album.id, "4.5")
      assert {:ok, _} = Reviews.rate_album(user_fixture(), album.id, 2)
      assert stats(album) == {3.25, 2}

      assert {:ok, %{value: 1.0}} = Reviews.rate_album(user, album.id, 1)
      assert stats(album) == {1.5, 2}

      assert {:ok, _} = Reviews.delete_rating(user, album.id)
      assert stats(album) == {2.0, 1}
      assert Reviews.get_user_rating_value(user.id, album.id) == nil
    end

    test "recusa valores inválidos sem gravar nada", %{user: user, album: album} do
      for value <- [0, 0.25, 4.3, 5.5, -1, "abc", "", nil, "1e308", %{}] do
        assert {:error, %Ecto.Changeset{}} = Reviews.rate_album(user, album.id, value)
      end

      assert stats(album) == {0.0, 0}
      assert {:error, :not_found} = Reviews.rate_album(user, "abc", 5)
    end

    test "não remove a nota de quem tem resenha", %{user: user, album: album} do
      {:ok, _} = Reviews.create_review(user, album.id, %{"body" => "Gostei", "rating" => "4"})

      assert {:error, :has_review} = Reviews.delete_rating(user, album.id)
      assert Reviews.get_user_rating_value(user.id, album.id) == 4.0
      assert Reviews.get_user_review(user.id, album.id).body == "Gostei"
      assert stats(album) == {4.0, 1}
    end

    test "toda escrita de nota trava o álbum", %{user: user, album: album} do
      test_pid = self()

      :telemetry.attach(
        {__MODULE__, test_pid},
        [:jukeboxd, :repo, :query],
        fn _event, _measure, meta, _config ->
          if self() == test_pid and meta.query =~ "FOR UPDATE", do: send(test_pid, :locked)
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach({__MODULE__, test_pid}) end)

      {:ok, _} = Reviews.rate_album(user, album.id, 4)
      assert_received :locked
      {:ok, _} = Reviews.delete_rating(user, album.id)
      assert_received :locked
      {:ok, entry} = Reviews.create_review(user, album.id, %{"body" => "Gostei", "rating" => 4})
      assert_received :locked
      {:ok, _} = Reviews.update_review(user, entry.review.id, %{"rating" => 5})
      assert_received :locked
    end
  end

  describe "resenhas" do
    test "grava resenha e nota juntas", %{user: user, album: album} do
      {:ok, _} = Reviews.rate_album(user, album.id, 1)

      assert {:ok, entry} =
               Reviews.create_review(user, album.id, %{"body" => " Gostei ", "rating" => "4.5"})

      assert %{review: %{body: "Gostei"}, rating: 4.5} = entry
      assert entry.user.id == user.id
      assert entry.album.id == album.id
      assert stats(album) == {4.5, 1}
      assert Reviews.count_reviews(album.id) == 1
    end

    test "nota ou texto inválido não grava nada", %{user: user, album: album} do
      for attrs <- [
            %{"body" => "Gostei"},
            %{"body" => "Gostei", "rating" => "4.3"},
            %{"body" => "  ", "rating" => "4"},
            %{"body" => %{}, "rating" => "4"}
          ] do
        assert {:error, %Ecto.Changeset{}} = Reviews.create_review(user, album.id, attrs)
      end

      assert Repo.aggregate(Review, :count) == 0
      assert Repo.aggregate(Rating, :count) == 0
    end

    test "segunda resenha do mesmo álbum é recusada e a nota não muda", %{
      user: user,
      album: album
    } do
      {:ok, _} = Reviews.create_review(user, album.id, %{"body" => "Gostei", "rating" => 4})

      assert {:error, changeset} =
               Reviews.create_review(user, album.id, %{"body" => "De novo", "rating" => 1})

      assert %{album_id: ["você já escreveu" <> _]} = errors_on(changeset)
      assert stats(album) == {4.0, 1}
    end

    test "editar traz a nota atual, salva a nova e recusa texto vazio", %{
      user: user,
      album: album
    } do
      {:ok, %{review: review}} =
        Reviews.create_review(user, album.id, %{"body" => "Gostei", "rating" => 4})

      assert {:ok, %{rating: 4.0}} = Reviews.fetch_owned_review(user, review.id)

      assert {:ok, %{rating: 2.5, review: %{body: "Mudei"}}} =
               Reviews.update_review(user, review.id, %{"body" => "Mudei", "rating" => "2.5"})

      assert stats(album) == {2.5, 1}

      assert {:error, changeset} =
               Reviews.update_review(user, review.id, %{"body" => "", "rating" => "5"})

      assert %{body: ["escreva sua resenha"]} = errors_on(changeset)
      assert stats(album) == {2.5, 1}
    end

    test "resenha alheia é forbidden e inexistente é not_found", %{user: user, album: album} do
      {:ok, %{review: review}} =
        Reviews.create_review(user, album.id, %{"body" => "Gostei", "rating" => 4})

      other = user_fixture()
      assert {:error, :forbidden} = Reviews.update_review(other, review.id, %{"body" => "Hack"})
      assert {:error, :forbidden} = Reviews.delete_review(other, review.id)
      assert {:error, :not_found} = Reviews.delete_review(user, Ecto.UUID.generate())
      assert {:error, :not_found} = Reviews.delete_review(user, "abc")
      assert Repo.get(Review, review.id).body == "Gostei"
    end

    test "apagar a resenha mantém a nota", %{user: user, album: album} do
      {:ok, %{review: review}} =
        Reviews.create_review(user, album.id, %{"body" => "Gostei", "rating" => 4})

      assert {:ok, _} = Reviews.delete_review(user, review.id)
      assert Reviews.get_user_review(user.id, album.id) == nil
      assert stats(album) == {4.0, 1}
    end

    test "listas não escondem itens", %{user: user, album: album} do
      for _ <- 1..21 do
        {:ok, _} =
          Reviews.create_review(user_fixture(), album.id, %{"body" => "Gostei", "rating" => 4})

        {:ok, _} =
          Reviews.create_review(user, album_fixture().id, %{"body" => "Gostei", "rating" => 4})
      end

      assert length(Reviews.list_reviews(album.id)) == 21
      assert length(Reviews.list_reviews_by_user(user.id)) == 21
      assert length(Reviews.list_recent_reviews(5)) == 5
    end
  end
end

defmodule Jukeboxd.Reviews do
  @moduledoc """
  Notas (estrelas) e resenhas de álbuns.

  Regras:
  * cada usuário tem no máximo UMA nota e UMA resenha por álbum;
  * toda resenha tem nota, por isso não se remove a nota de quem tem resenha;
  * a nota média e a quantidade de notas do álbum são recalculadas na mesma
    transação em que a nota muda.
  """

  import Ecto.Query, warn: false

  alias Ecto.Multi
  alias Jukeboxd.{Catalog, Repo}
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.Album
  alias Jukeboxd.Reviews.{Rating, Review}

  @rating_upsert [
    on_conflict: {:replace, [:value, :updated_at]},
    conflict_target: [:user_id, :album_id],
    returning: true
  ]

  ## Notas

  def get_user_rating_value(user_id, album_id) do
    Repo.one(
      from r in Rating,
        where: r.user_id == ^user_id and r.album_id == ^album_id,
        select: r.value
    )
  end

  @doc "Cria ou altera a nota do usuário para o álbum."
  def rate_album(%User{} = user, album_id, value) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      changeset = Rating.changeset(%Rating{user_id: user.id, album_id: album.id}, %{value: value})

      lock_album(album.id)
      |> Multi.insert(:rating, changeset, @rating_upsert)
      |> refresh_album_stats()
      |> run(:rating)
    end
  end

  def delete_rating(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      lock_album(album.id)
      |> Multi.run(:review, fn repo, _changes ->
        if repo.get_by(Review, user_id: user.id, album_id: album.id),
          do: {:error, :has_review},
          else: {:ok, nil}
      end)
      |> Multi.delete_all(
        :delete,
        from(r in Rating, where: r.user_id == ^user.id and r.album_id == ^album.id)
      )
      |> refresh_album_stats()
      |> run(:album)
    end
  end

  ## Resenhas

  def list_reviews(album_id) do
    entries_query() |> where([r], r.album_id == ^album_id) |> Repo.all()
  end

  def count_reviews(album_id) do
    Repo.aggregate(from(r in Review, where: r.album_id == ^album_id), :count)
  end

  def list_recent_reviews(limit), do: entries_query() |> limit(^limit) |> Repo.all()

  def list_reviews_by_user(user_id) do
    entries_query() |> where([r], r.user_id == ^user_id) |> Repo.all()
  end

  def get_user_review(user_id, album_id) do
    Review |> Repo.get_by(user_id: user_id, album_id: album_id) |> put_rating()
  end

  def fetch_owned_review(%User{id: user_id}, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Review{} = review <- Repo.get(Review, uuid) do
      if review.user_id == user_id, do: {:ok, put_rating(review)}, else: {:error, :forbidden}
    else
      _ -> {:error, :not_found}
    end
  end

  def create_review(%User{} = user, album_id, attrs) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      changeset = Review.changeset(%Review{user_id: user.id, album_id: album.id}, attrs)
      save_review(album.id, &Multi.insert(&1, :review, changeset))
    end
  end

  def update_review(%User{} = user, review_id, attrs) do
    with {:ok, review} <- fetch_owned_review(user, review_id) do
      changeset = Review.changeset(review, attrs)
      save_review(review.album_id, &Multi.update(&1, :review, changeset))
    end
  end

  @doc "Apaga só a resenha; a nota continua."
  def delete_review(%User{} = user, review_id) do
    with {:ok, review} <- fetch_owned_review(user, review_id), do: Repo.delete(review)
  end

  def change_review(%Review{} = review, attrs \\ %{}), do: Review.changeset(review, attrs)

  # Resenha e nota são gravadas juntas: ou as duas, ou nenhuma.
  defp save_review(album_id, write_review) do
    result =
      lock_album(album_id)
      |> write_review.()
      |> Multi.insert(
        :rating,
        fn %{review: review} ->
          Rating.changeset(
            %Rating{user_id: review.user_id, album_id: album_id},
            %{value: review.rating}
          )
        end,
        @rating_upsert
      )
      |> refresh_album_stats()
      |> run(:review)

    with {:ok, review} <- result do
      {:ok, entries_query() |> where([r], r.id == ^review.id) |> Repo.one!()}
    end
  end

  ## Passos comuns das transações

  # A trava faz duas notas simultâneas no mesmo álbum esperarem a vez.
  defp lock_album(album_id) do
    Multi.run(Multi.new(), :album, fn repo, _changes ->
      case repo.one(from a in Album, where: a.id == ^album_id, lock: "FOR UPDATE") do
        nil -> {:error, :not_found}
        album -> {:ok, album}
      end
    end)
  end

  defp refresh_album_stats(multi) do
    Multi.run(multi, :stats, fn repo, %{album: album} ->
      {avg, count} =
        repo.one(
          from r in Rating, where: r.album_id == ^album.id, select: {avg(r.value), count(r.id)}
        )

      avg = if avg, do: Float.round(avg, 2), else: 0.0

      repo.update_all(
        from(a in Album, where: a.id == ^album.id),
        set: [rating_avg: avg, ratings_count: count]
      )

      {:ok, avg}
    end)
  end

  defp run(multi, key) do
    case Repo.transaction(multi) do
      {:ok, changes} -> {:ok, changes[key]}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  defp put_rating(nil), do: nil

  defp put_rating(review),
    do: %{review | rating: get_user_rating_value(review.user_id, review.album_id)}

  # Resenha + autor + álbum + a nota que o autor deu a esse álbum (se houver).
  defp entries_query do
    from r in Review,
      join: u in assoc(r, :user),
      join: a in assoc(r, :album),
      join: ar in assoc(a, :artist),
      left_join: rt in Rating,
      on: rt.user_id == r.user_id and rt.album_id == r.album_id,
      order_by: [desc: r.inserted_at, asc: r.id],
      select: %{review: r, user: u, album: a, artist: ar, rating: rt.value}
  end
end

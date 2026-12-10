defmodule Jukeboxd.Reviews do
  @moduledoc """
  Notas (estrelas), resenhas, curtidas e comentários de álbuns.

  Regras:
  * cada usuário tem no máximo UMA nota por álbum;
  * a nota média e a quantidade de notas do álbum são recalculadas na mesma
    transação em que a nota muda;
  * cada evento (nota, resenha) gera uma atividade para o feed, na mesma
    transação, e ela é removida quando o evento é desfeito.
  """

  import Ecto.Query, warn: false

  alias Ecto.{Changeset, Multi}
  alias Jukeboxd.{Catalog, Pagination, Repo, Social}
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.Album
  alias Jukeboxd.Reviews.{Rating, Review, ReviewComment, ReviewLike}

  ## Notas

  def get_user_rating_value(user_id, album_id) do
    Repo.one(
      from(r in Rating,
        where: r.user_id == ^user_id and r.album_id == ^album_id,
        select: r.value
      )
    )
  end

  def get_user_track_rating_value(user_id, track_id) do
    Repo.one(
      from(r in Rating, where: r.user_id == ^user_id and r.track_id == ^track_id, select: r.value)
    )
  end

  @doc "Cria ou altera a nota do usuário para uma faixa. `value` vai de 0.5 a 5."
  def rate_track(%User{} = user, track_id, value) when is_number(value) do
    with {:ok, track} <- Catalog.fetch_track(track_id) do
      previous = get_user_track_rating_value(user.id, track.id)

      changeset =
        Rating.changeset(%Rating{user_id: user.id, track_id: track.id}, %{value: round(value * 2)})

      Multi.new()
      |> Multi.insert(:rating, changeset,
        on_conflict: {:replace, [:value, :updated_at]},
        conflict_target: {:unsafe_fragment, "(user_id, track_id) WHERE track_id IS NOT NULL"},
        returning: true
      )
      |> Multi.run(:activity, fn _repo, %{rating: rating} ->
        maybe_record_track_rating(user, track, previous, rating)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{rating: rating}} -> {:ok, rating}
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  def rate_track(%User{}, _track_id, _value),
    do: {:error, %Rating{} |> Rating.changeset(%{}) |> Map.put(:action, :insert)}

  def delete_track_rating(%User{} = user, track_id) do
    with {:ok, track} <- Catalog.fetch_track(track_id) do
      Multi.new()
      |> Multi.delete_all(
        :delete,
        from(r in Rating, where: r.user_id == ^user.id and r.track_id == ^track.id)
      )
      |> Multi.run(:activity, fn _repo, %{delete: {count, _}} ->
        maybe_unrecord_track_rating(user, track.id, count)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, _changes} -> :ok
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  def list_track_reviews(track_id, params \\ %{}, viewer_id \\ nil) do
    {limit, offset} = Pagination.limit_offset(params, 20)

    Repo.all(
      from(r in Review,
        join: u in assoc(r, :user),
        join: t in assoc(r, :track),
        join: a in assoc(t, :album),
        join: ar in assoc(a, :artist),
        left_join: rt in Rating,
        on: rt.user_id == r.user_id and rt.track_id == t.id,
        where: r.track_id == ^track_id and is_nil(r.deleted_at),
        order_by: [desc: r.inserted_at],
        limit: ^limit,
        offset: ^offset,
        select: %{
          review: r,
          user: u,
          track: t,
          album: a,
          artist: ar,
          rating: rt.value,
          likes_count: fragment("(SELECT count(*) FROM review_likes WHERE review_id = ?)", r.id),
          comments_count:
            fragment("(SELECT count(*) FROM review_comments WHERE review_id = ?)", r.id),
          liked:
            fragment(
              "EXISTS (SELECT 1 FROM review_likes WHERE review_id = ? AND user_id = ?)",
              r.id,
              type(^viewer_id, :binary_id)
            )
        }
      )
    )
  end

  def create_track_review(%User{} = user, track_id, attrs) do
    with {:ok, track} <- Catalog.fetch_track(track_id) do
      changeset = Review.changeset(%Review{user_id: user.id, track_id: track.id}, attrs)

      Multi.new()
      |> Multi.insert(:review, changeset)
      |> Multi.run(:activity, fn _repo, %{review: review} ->
        meta =
          Map.merge(track_activity_meta(track), %{
            excerpt: excerpt(review.body),
            rating:
              get_user_track_rating_value(user.id, track.id) &&
                get_user_track_rating_value(user.id, track.id) / 2
          })

        Social.record(user, :reviewed, :review, review.id, meta)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{review: review}} -> {:ok, get_track_review_entry!(review.id, user.id)}
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  defp track_activity_meta(track) do
    %{
      trackId: track.id,
      title: track.title,
      albumId: track.album.id,
      albumTitle: track.album.title,
      artist: track.album.artist.name
    }
  end

  defp get_track_review_entry!(id, viewer_id) do
    Repo.one!(
      from(r in Review,
        join: u in assoc(r, :user),
        join: t in assoc(r, :track),
        join: a in assoc(t, :album),
        join: ar in assoc(a, :artist),
        left_join: rt in Rating,
        on: rt.user_id == r.user_id and rt.track_id == t.id,
        where: r.id == ^id,
        select: %{
          review: r,
          user: u,
          track: t,
          album: a,
          artist: ar,
          rating: rt.value,
          likes_count: fragment("(SELECT count(*) FROM review_likes WHERE review_id = ?)", r.id),
          comments_count:
            fragment("(SELECT count(*) FROM review_comments WHERE review_id = ?)", r.id),
          liked:
            fragment(
              "EXISTS (SELECT 1 FROM review_likes WHERE review_id = ? AND user_id = ?)",
              r.id,
              type(^viewer_id, :binary_id)
            )
        }
      )
    )
  end

  @doc "Cria ou altera a nota do usuário para o álbum. `value` vai de 0.5 a 5."
  def rate_album(%User{} = user, album_id, value) when is_number(value) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      previous = get_user_rating_value(user.id, album.id)

      changeset =
        Rating.changeset(%Rating{user_id: user.id, album_id: album.id}, %{value: round(value * 2)})

      Multi.new()
      |> Multi.insert(:rating, changeset,
        on_conflict: {:replace, [:value, :updated_at]},
        conflict_target: {:unsafe_fragment, "(user_id, album_id) WHERE album_id IS NOT NULL"},
        returning: true
      )
      |> Multi.run(:stats, fn repo, _changes -> {:ok, refresh_album_stats(repo, album.id)} end)
      |> Multi.run(:activity, fn _repo, %{rating: rating} ->
        maybe_record_album_rating(user, album, previous, rating)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{rating: rating}} -> {:ok, rating}
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  # nota ausente ou que não é número: responde 422 em vez de quebrar
  def rate_album(%User{}, _album_id, _value) do
    {:error, %Rating{} |> Rating.changeset(%{}) |> Map.put(:action, :insert)}
  end

  def delete_rating(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      Multi.new()
      |> Multi.delete_all(
        :delete,
        from(r in Rating, where: r.user_id == ^user.id and r.album_id == ^album.id)
      )
      |> Multi.run(:stats, fn repo, _changes -> {:ok, refresh_album_stats(repo, album.id)} end)
      |> Multi.run(:activity, fn _repo, %{delete: {count, _}} ->
        maybe_unrecord_album_rating(user, album.id, count)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, _changes} -> :ok
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  defp refresh_album_stats(repo, album_id) do
    {avg, count} =
      repo.one(
        from(r in Rating,
          where: r.album_id == ^album_id,
          select: {type(avg(r.value), :float), count(r.id)}
        )
      )

    avg = if avg, do: Float.round(avg / 2, 2), else: 0.0

    repo.update_all(
      from(a in Album, where: a.id == ^album_id),
      set: [rating_avg: avg, ratings_count: count]
    )

    :ok
  end

  ## Resenhas

  def list_reviews(album_id, params \\ %{}, viewer_id \\ nil) do
    {limit, offset} = Pagination.limit_offset(params, 20)

    entries_query(viewer_id)
    |> where([r], r.album_id == ^album_id and is_nil(r.deleted_at))
    |> order_by([r], desc: r.inserted_at)
    |> limit(^limit)
    |> offset(^offset)
    |> Repo.all()
  end

  def list_reviews_by_user(user_id, params \\ %{}, viewer_id \\ nil) do
    {limit, offset} = Pagination.limit_offset(params, 20)
    fetch_limit = limit + offset

    album_reviews =
      Repo.all(
        from(r in entries_query(viewer_id),
          where: r.user_id == ^user_id and is_nil(r.deleted_at),
          order_by: [desc: r.inserted_at],
          limit: ^fetch_limit
        )
      )

    track_reviews =
      track_reviews_by_user(user_id, viewer_id, fetch_limit, 0)

    (album_reviews ++ track_reviews)
    |> Enum.sort_by(& &1.review.inserted_at, {:desc, DateTime})
    |> Enum.drop(offset)
    |> Enum.take(limit)
  end

  def list_track_reviews_by_user(user_id, params \\ %{}, viewer_id \\ nil) do
    {limit, offset} = Pagination.limit_offset(params, 20)
    track_reviews_by_user(user_id, viewer_id, limit, offset)
  end

  # `limit` não é limitado a 100 aqui: a mescla com resenhas de álbum precisa de
  # `limit + offset` linhas para paginar corretamente além da quinta página.
  defp track_reviews_by_user(user_id, viewer_id, limit, offset) do
    Repo.all(
      from(r in Review,
        join: u in assoc(r, :user),
        join: t in assoc(r, :track),
        join: a in assoc(t, :album),
        join: ar in assoc(a, :artist),
        left_join: rt in Rating,
        on: rt.user_id == r.user_id and rt.track_id == t.id,
        where: r.user_id == ^user_id and is_nil(r.deleted_at),
        order_by: [desc: r.inserted_at],
        limit: ^limit,
        offset: ^offset,
        select: %{
          review: r,
          user: u,
          track: t,
          album: a,
          artist: ar,
          rating: rt.value,
          likes_count: fragment("(SELECT count(*) FROM review_likes WHERE review_id = ?)", r.id),
          comments_count:
            fragment("(SELECT count(*) FROM review_comments WHERE review_id = ?)", r.id),
          liked:
            fragment(
              "EXISTS (SELECT 1 FROM review_likes WHERE review_id = ? AND user_id = ?)",
              r.id,
              type(^viewer_id, :binary_id)
            )
        }
      )
    )
  end

  def create_review(%User{} = user, album_id, attrs) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      changeset = Review.changeset(%Review{user_id: user.id, album_id: album.id}, attrs)

      Multi.new()
      |> Multi.insert(:review, changeset)
      |> Multi.run(:activity, fn _repo, %{review: review} ->
        record_review_activity(user, album, review)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{review: review}} -> {:ok, get_entry!(review.id, user.id)}
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  def update_review(%User{} = user, review_id, attrs) do
    with {:ok, review} <- fetch_owned_review(user, review_id) do
      Multi.new()
      |> Multi.update(:review, Review.changeset(review, attrs))
      |> Multi.run(:activity, fn _repo, %{review: updated} ->
        update_review_activity(user, updated)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{review: updated}} ->
          entry =
            if updated.track_id,
              do: get_track_review_entry!(updated.id, user.id),
              else: get_entry!(updated.id, user.id)

          {:ok, entry}

        {:error, _step, reason, _changes} ->
          {:error, reason}
      end
    end
  end

  def delete_review(%User{} = user, review_id) do
    with {:ok, review} <- fetch_owned_review(user, review_id) do
      Multi.new()
      |> Multi.update(
        :review,
        Ecto.Changeset.change(review,
          deleted_at: DateTime.utc_now() |> DateTime.truncate(:second)
        )
      )
      |> Multi.run(:activity, fn _repo, _changes ->
        unrecord_review_activity(user, review.id)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, _changes} -> :ok
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  defp excerpt(body), do: String.slice(body || "", 0, 280)

  defp maybe_record_track_rating(_user, _track, previous, %{value: value})
       when previous == value,
       do: {:ok, nil}

  defp maybe_record_track_rating(user, track, _previous, rating) do
    Social.replace(
      user,
      :rated,
      :track,
      track.id,
      Map.put(track_activity_meta(track), :rating, rating.value / 2)
    )
  end

  defp maybe_unrecord_track_rating(user, track_id, count) when count > 0,
    do: {:ok, Social.unrecord(user, :rated, :track, track_id)}

  defp maybe_unrecord_track_rating(_user, _track_id, _count), do: {:ok, nil}

  defp maybe_record_album_rating(_user, _album, previous, %{value: value})
       when previous == value,
       do: {:ok, nil}

  defp maybe_record_album_rating(user, album, _previous, rating) do
    Social.replace(
      user,
      :rated,
      :album,
      album.id,
      Map.put(Social.album_meta(album), :rating, rating.value / 2)
    )
  end

  defp maybe_unrecord_album_rating(user, album_id, count) when count > 0,
    do: {:ok, Social.unrecord(user, :rated, :album, album_id)}

  defp maybe_unrecord_album_rating(_user, _album_id, _count), do: {:ok, nil}

  defp record_review_activity(user, album, review) do
    rating = get_user_rating_value(user.id, album.id)

    meta =
      album
      |> Social.album_meta()
      |> Map.merge(%{excerpt: excerpt(review.body), rating: rating && rating / 2})

    Social.record(user, :reviewed, :review, review.id, meta)
  end

  defp update_review_activity(user, updated) do
    {:ok,
     Social.merge_metadata(user, :reviewed, :review, updated.id, %{
       excerpt: excerpt(updated.body)
     })}
  end

  defp unrecord_review_activity(user, review_id) do
    {:ok, Social.unrecord(user, :reviewed, :review, review_id)}
  end

  defp fetch_review(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %Review{deleted_at: nil} = review <- Repo.get(Review, uuid) do
      {:ok, review}
    else
      _ -> {:error, :not_found}
    end
  end

  defp fetch_owned_review(%User{id: user_id}, id) do
    with {:ok, review} <- fetch_review(id) do
      if review.user_id == user_id, do: {:ok, review}, else: {:error, :forbidden}
    end
  end

  @doc "Em lote, para o feed: `%{review_id => %{album_id, likes_count, comments_count, liked}}` (sem apagadas)."
  def feed_stats([], _viewer_id), do: %{}

  def feed_stats(ids, viewer_id) do
    from(r in Review,
      where: r.id in ^ids and is_nil(r.deleted_at),
      select:
        {r.id,
         %{
           album_id: r.album_id,
           likes_count: fragment("(SELECT count(*) FROM review_likes WHERE review_id = ?)", r.id),
           comments_count:
             fragment("(SELECT count(*) FROM review_comments WHERE review_id = ?)", r.id),
           liked:
             fragment(
               "EXISTS (SELECT 1 FROM review_likes WHERE review_id = ? AND user_id = ?)",
               r.id,
               type(^viewer_id, :binary_id)
             )
         }}
    )
    |> Repo.all()
    |> Map.new()
  end

  ## Curtidas

  def like_review(%User{} = user, review_id) do
    with {:ok, review} <- fetch_review(review_id) do
      Repo.insert(%ReviewLike{review_id: review.id, user_id: user.id}, on_conflict: :nothing)
      Social.notify("review_like", user.id, review.user_id, review.id)
      {:ok, %{liked: true, likesCount: count_likes(review.id)}}
    end
  end

  def unlike_review(%User{} = user, review_id) do
    with {:ok, review} <- fetch_review(review_id) do
      Repo.delete_all(
        from(l in ReviewLike, where: l.review_id == ^review.id and l.user_id == ^user.id)
      )

      {:ok, %{liked: false, likesCount: count_likes(review.id)}}
    end
  end

  @doc "Quem curtiu a resenha, do mais recente ao mais antigo."
  def likers(review_id) do
    with {:ok, review} <- fetch_review(review_id) do
      {:ok,
       Repo.all(
         from(l in ReviewLike,
           join: u in assoc(l, :user),
           where: l.review_id == ^review.id,
           order_by: [desc: l.inserted_at],
           select: u
         )
       )}
    end
  end

  defp count_likes(review_id),
    do: Repo.aggregate(from(l in ReviewLike, where: l.review_id == ^review_id), :count)

  ## Comentários

  def list_comments(review_id, params \\ %{}) do
    with {:ok, review} <- fetch_review(review_id) do
      {limit, offset} = Pagination.limit_offset(params, 50)

      comments =
        Repo.all(
          from(c in ReviewComment,
            join: u in assoc(c, :user),
            where: c.review_id == ^review.id,
            order_by: [asc: c.inserted_at],
            limit: ^limit,
            offset: ^offset,
            select: %{comment: c, user: u}
          )
        )

      {:ok, comments}
    end
  end

  def add_comment(%User{} = user, review_id, attrs) do
    with {:ok, review} <- fetch_review(review_id),
         {:ok, comment} <-
           %ReviewComment{review_id: review.id, user_id: user.id}
           |> comment_changeset(attrs)
           |> Repo.insert() do
      Social.notify("review_comment", user.id, review.user_id, review.id)
      {:ok, %{comment: comment, user: user}}
    end
  end

  defp comment_changeset(comment, attrs) do
    comment
    |> Changeset.cast(attrs, [:body])
    |> Changeset.update_change(:body, &String.trim/1)
    |> Changeset.validate_required([:body], message: "escreva um comentário")
    |> Changeset.validate_length(:body, max: 1000, message: "deve ter até 1000 caracteres")
  end

  # Resenha + autor + álbum + a nota que o autor deu + contadores + se `viewer_id` curtiu.
  defp entries_query(viewer_id) do
    from(r in Review,
      join: u in assoc(r, :user),
      join: a in assoc(r, :album),
      join: ar in assoc(a, :artist),
      left_join: rt in Rating,
      on: rt.user_id == r.user_id and rt.album_id == r.album_id,
      select: %{
        review: r,
        user: u,
        album: a,
        artist: ar,
        rating: rt.value,
        likes_count: fragment("(SELECT count(*) FROM review_likes WHERE review_id = ?)", r.id),
        comments_count:
          fragment("(SELECT count(*) FROM review_comments WHERE review_id = ?)", r.id),
        liked:
          fragment(
            "EXISTS (SELECT 1 FROM review_likes WHERE review_id = ? AND user_id = ?)",
            r.id,
            type(^viewer_id, :binary_id)
          )
      }
    )
  end

  defp get_entry!(id, viewer_id),
    do: viewer_id |> entries_query() |> where([r], r.id == ^id) |> Repo.one!()
end

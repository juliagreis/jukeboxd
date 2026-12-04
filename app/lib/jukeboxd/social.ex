defmodule Jukeboxd.Social do
  @moduledoc "Seguidores, sugestões de quem seguir e o feed de atividade."

  import Ecto.Query, warn: false

  alias Jukeboxd.{Accounts, Repo}
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.Album
  alias Jukeboxd.Library.DiaryEntry
  alias Jukeboxd.Reviews.{Rating, Review}
  alias Jukeboxd.Social.Follow

  # shortcut: no máximo 100 pessoas por lista, trocar por paginação se crescer
  @people_limit 100

  @doc "Idempotente: seguir duas vezes não gera erro nem duplicata."
  def follow(%User{} = user, handle) do
    with {:ok, target} <- Accounts.fetch_user_by_handle(handle),
         :ok <- not_self(user, target) do
      Repo.insert!(%Follow{follower_id: user.id, followed_id: target.id},
        on_conflict: :nothing,
        conflict_target: [:follower_id, :followed_id]
      )

      {:ok, target}
    end
  end

  @doc "Idempotente: deixar de seguir quem não se segue também dá `{:ok, user}`."
  def unfollow(%User{} = user, handle) do
    with {:ok, target} <- Accounts.fetch_user_by_handle(handle),
         :ok <- not_self(user, target) do
      Repo.delete_all(
        from f in Follow, where: f.follower_id == ^user.id and f.followed_id == ^target.id
      )

      {:ok, target}
    end
  end

  defp not_self(user, target),
    do: if(user.id == target.id, do: {:error, :self}, else: :ok)

  def following?(user_id, other_id) do
    Repo.exists?(
      from f in Follow, where: f.follower_id == ^user_id and f.followed_id == ^other_id
    )
  end

  def list_followers(user_id) do
    Repo.all(
      from u in User,
        join: f in Follow,
        on: f.follower_id == u.id,
        where: f.followed_id == ^user_id,
        order_by: [desc: f.inserted_at, asc: f.id],
        limit: @people_limit
    )
  end

  def list_following(user_id) do
    Repo.all(
      from u in User,
        join: f in Follow,
        on: f.followed_id == u.id,
        where: f.follower_id == ^user_id,
        order_by: [desc: f.inserted_at, asc: f.id],
        limit: @people_limit
    )
  end

  def counts(user_id) do
    %{
      followers: Repo.aggregate(from(f in Follow, where: f.followed_id == ^user_id), :count),
      following: Repo.aggregate(from(f in Follow, where: f.follower_id == ^user_id), :count)
    }
  end

  @doc "Quem o usuário ainda não segue (menos ele mesmo), os mais seguidos primeiro."
  def suggestions(%User{} = user, limit) do
    Repo.all(
      from u in User,
        left_join: f in Follow,
        on: f.followed_id == u.id,
        where: u.id != ^user.id,
        where:
          u.id not in subquery(
            from f2 in Follow, where: f2.follower_id == ^user.id, select: f2.followed_id
          ),
        group_by: u.id,
        order_by: [desc: count(f.id), asc: u.name, asc: u.id],
        limit: ^limit
    )
  end

  @doc """
  Resenhas e escutas de quem o usuário segue, da mais recente para a mais antiga.
  Cada item: `%{kind: :review | :listen, id, at, body, user, album, artist, rating}`.
  A anotação do diário nunca entra aqui.
  """
  def feed(%User{} = user, limit) do
    reviews =
      from r in Review,
        join: f in Follow,
        on: f.followed_id == r.user_id and f.follower_id == ^user.id,
        join: u in assoc(r, :user),
        join: a in assoc(r, :album),
        join: ar in assoc(a, :artist),
        left_join: rt in Rating,
        on: rt.user_id == r.user_id and rt.album_id == r.album_id,
        order_by: [desc: r.inserted_at, asc: r.id],
        limit: ^limit,
        select: %{
          kind: :review,
          id: r.id,
          at: r.inserted_at,
          body: r.body,
          user: u,
          album: a,
          artist: ar,
          rating: rt.value
        }

    listens =
      from e in DiaryEntry,
        join: f in Follow,
        on: f.followed_id == e.user_id and f.follower_id == ^user.id,
        join: u in assoc(e, :user),
        join: a in Album,
        on: a.id == e.album_id,
        join: ar in assoc(a, :artist),
        left_join: rt in Rating,
        on: rt.user_id == e.user_id and rt.album_id == e.album_id,
        order_by: [desc: e.inserted_at, asc: e.id],
        limit: ^limit,
        select: %{
          kind: :listen,
          id: e.id,
          at: e.inserted_at,
          body: nil,
          user: u,
          album: a,
          artist: ar,
          rating: rt.value
        }

    # sort_by é estável: primeiro o id (desempate), depois a data
    (Repo.all(reviews) ++ Repo.all(listens))
    |> Enum.sort_by(& &1.id)
    |> Enum.sort_by(& &1.at, {:desc, DateTime})
    |> Enum.take(limit)
  end
end

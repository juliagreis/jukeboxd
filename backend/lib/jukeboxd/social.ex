defmodule Jukeboxd.Social do
  @moduledoc "Follows, feed de atividades e sugestões de quem seguir."

  import Ecto.Query
  alias Jukeboxd.{Accounts, Repo}
  alias Jukeboxd.Social.{Activity, Follow}

  ## Follows

  def follow(user, handle) do
    with %{} = target <- Accounts.get_user_by_handle(handle), false <- target.id == user.id do
      already? = following?(user.id, target.id)

      Repo.insert(%Follow{follower_id: user.id, followee_id: target.id}, on_conflict: :nothing)

      unless already? do
        record(user, :followed, :user, target.id, %{handle: target.handle, name: target.name})
      end

      {:ok, target}
    else
      nil -> {:error, :not_found}
      true -> {:error, :forbidden}
    end
  end

  def unfollow(user, handle) do
    case Accounts.get_user_by_handle(handle) do
      %{} = target ->
        Repo.delete_all(
          from(f in Follow, where: f.follower_id == ^user.id and f.followee_id == ^target.id)
        )

        unrecord(user, :followed, :user, target.id)
        :ok

      nil ->
        {:error, :not_found}
    end
  end

  def following?(user_id, other_id),
    do:
      Repo.exists?(
        from(f in Follow, where: f.follower_id == ^user_id and f.followee_id == ^other_id)
      )

  def followers(user_id),
    do:
      Repo.all(
        from(f in Follow,
          join: u in assoc(f, :follower),
          where: f.followee_id == ^user_id,
          select: u
        )
      )

  def following(user_id),
    do:
      Repo.all(
        from(f in Follow,
          join: u in assoc(f, :followee),
          where: f.follower_id == ^user_id,
          select: u
        )
      )

  ## Feed

  def feed(user_id, limit \\ 50) do
    Repo.all(
      from(a in Activity,
        join: f in Follow,
        on: f.followee_id == a.actor_id,
        where: f.follower_id == ^user_id,
        order_by: [desc: a.inserted_at, desc: a.id],
        limit: ^max(1, min(limit, 100)),
        preload: [:actor]
      )
    )
  end

  @doc "Cria uma atividade. Chame dentro da mesma transação do evento (ex.: `Multi.run`)."
  def record(actor, verb, target_type, target_id, metadata \\ %{}) do
    Repo.insert(%Activity{
      actor_id: actor.id,
      verb: to_string(verb),
      target_type: to_string(target_type),
      target_id: target_id,
      metadata: metadata
    })
  end

  @doc "Remove a atividade de um evento desfeito."
  def unrecord(actor, verb, target_type, target_id) do
    Repo.delete_all(activity_query(actor, verb, target_type, target_id))
    :ok
  end

  @doc "Para eventos que se repetem (mudar a nota): mantém só a atividade mais recente."
  def replace(actor, verb, target_type, target_id, metadata \\ %{}) do
    unrecord(actor, verb, target_type, target_id)
    record(actor, verb, target_type, target_id, metadata)
  end

  @doc "Atualiza campos do metadata de uma atividade existente, sem mudar a data dela."
  def merge_metadata(actor, verb, target_type, target_id, extra) do
    case Repo.one(activity_query(actor, verb, target_type, target_id)) do
      nil ->
        :ok

      %Activity{} = activity ->
        extra = Map.new(extra, fn {k, v} -> {to_string(k), v} end)

        Repo.update_all(
          from(a in Activity, where: a.id == ^activity.id),
          set: [metadata: Map.merge(activity.metadata || %{}, extra)]
        )

        :ok
    end
  end

  @doc "Resumo do álbum guardado no metadata (o álbum precisa estar com `:artist` carregado)."
  def album_meta(album) do
    %{
      albumId: album.id,
      title: album.title,
      artist: album.artist.name,
      cover: album.cover_url,
      year: album.release_year
    }
  end

  defp activity_query(actor, verb, target_type, target_id) do
    verb = to_string(verb)
    target_type = to_string(target_type)

    from(a in Activity,
      where:
        a.actor_id == ^actor.id and a.verb == ^verb and a.target_type == ^target_type and
          a.target_id == ^target_id
    )
  end

  ## Sugestões de quem seguir

  @doc "Amigos de amigos; completa com os mais seguidos. Visitante (nil) recebe só os mais seguidos."
  def suggestions(user, limit \\ 10) do
    followed =
      if user,
        do: Repo.all(from(f in Follow, where: f.follower_id == ^user.id, select: f.followee_id)),
        else: []

    exclude = if user, do: [user.id | followed], else: []

    friends_of_friends =
      if user do
        Repo.all(
          from(f1 in Follow,
            join: f2 in Follow,
            on: f2.follower_id == f1.followee_id,
            join: u in assoc(f2, :followee),
            where: f1.follower_id == ^user.id and f2.followee_id not in ^exclude,
            group_by: u.id,
            order_by: [desc: count(f2.followee_id)],
            limit: ^limit,
            select: u
          )
        )
      else
        []
      end

    missing = limit - length(friends_of_friends)

    popular =
      if missing > 0 do
        skip = exclude ++ Enum.map(friends_of_friends, & &1.id)

        Repo.all(
          from(f in Follow,
            join: u in assoc(f, :followee),
            where: f.followee_id not in ^skip,
            group_by: u.id,
            order_by: [desc: count(f.followee_id)],
            limit: ^missing,
            select: u
          )
        )
      else
        []
      end

    friends_of_friends ++ popular
  end
end

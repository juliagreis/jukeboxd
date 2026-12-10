defmodule Jukeboxd.Social do
  @moduledoc "Follows, feed de atividades e sugestões de quem seguir."

  import Ecto.Query
  alias Jukeboxd.{Accounts, Repo, Reviews}
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.Album
  alias Jukeboxd.Reviews.Rating
  alias Jukeboxd.Social.{Activity, Follow, Notification}

  ## Follows

  def follow(user, handle) do
    with %{} = target <- Accounts.get_user_by_handle(handle), false <- target.id == user.id do
      already? = following?(user.id, target.id)

      Repo.insert(%Follow{follower_id: user.id, followee_id: target.id}, on_conflict: :nothing)

      unless already? do
        record(user, :followed, :user, target.id, %{handle: target.handle, name: target.name})
        notify("follow", user.id, target.id)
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

  @doc "Dos `user_ids`, os que `viewer` segue (viewer nil: nenhum)."
  def followed_ids(nil, _user_ids), do: MapSet.new()

  def followed_ids(viewer, user_ids) do
    from(f in Follow,
      where: f.follower_id == ^viewer.id and f.followee_id in ^user_ids,
      select: f.followee_id
    )
    |> Repo.all()
    |> MapSet.new()
  end

  ## Notificações

  @doc """
  Cria a notificação (nunca para si). `follow` e `review_like` não se repetem;
  `list_item` não se repete para a mesma lista e álbum (`extra`: `list_id`, `album_id`).
  """
  def notify(type, actor_id, recipient_id, review_id \\ nil, extra \\ %{})
  def notify(_type, id, id, _review_id, _extra), do: :ok

  def notify(type, actor_id, recipient_id, review_id, extra) do
    base =
      from(n in Notification,
        where: n.recipient_id == ^recipient_id and n.actor_id == ^actor_id and n.type == ^type
      )

    dup? =
      type not in ["review_comment"] and
        Repo.exists?(
          cond do
            review_id ->
              where(base, [n], n.review_id == ^review_id)

            extra[:list_id] ->
              where(base, [n], n.list_id == ^extra.list_id and n.album_id == ^extra.album_id)

            true ->
              where(base, [n], is_nil(n.review_id))
          end
        )

    unless dup? do
      Repo.insert!(%Notification{
        type: type,
        actor_id: actor_id,
        recipient_id: recipient_id,
        review_id: review_id,
        list_id: extra[:list_id],
        album_id: extra[:album_id]
      })
    end

    :ok
  end

  @doc "As 30 mais recentes e o total de não lidas: `{[%{notification, actor, review, list, album}], n}`."
  def list_notifications(user_id) do
    items =
      Repo.all(
        from(n in Notification,
          join: actor in assoc(n, :actor),
          left_join: r in assoc(n, :review),
          left_join: a in assoc(r, :album),
          left_join: l in assoc(n, :list),
          left_join: na in assoc(n, :album),
          where: n.recipient_id == ^user_id and (is_nil(n.review_id) or is_nil(r.deleted_at)),
          order_by: [desc: n.inserted_at, desc: n.id],
          limit: 30,
          select: %{
            notification: n,
            actor: actor,
            review: %{id: r.id, album_id: a.id, album_title: a.title},
            list: %{id: l.id, title: l.title},
            album: %{id: na.id, title: na.title}
          }
        )
      )

    {items, unread_count(user_id)}
  end

  def unread_count(user_id),
    do:
      Repo.aggregate(
        from(n in Notification, where: n.recipient_id == ^user_id and is_nil(n.read_at)),
        :count
      )

  def mark_all_read(user_id) do
    Repo.update_all(
      from(n in Notification, where: n.recipient_id == ^user_id and is_nil(n.read_at)),
      set: [read_at: DateTime.utc_now() |> DateTime.truncate(:second)]
    )

    :ok
  end

  ## Feed

  @doc """
  Feed com o metadata completado a partir do álbum (atividades antigas ou sem título) e,
  nas resenhas, os contadores. Descarta o que não dá para resolver (sem título ou resenha apagada).
  Devolve `[%{activity: a, metadata: map, review: map | nil}]`.
  """
  def feed_items(viewer_id, limit \\ 50) do
    activities = feed(viewer_id, limit)

    reviews =
      Reviews.feed_stats(
        for(%{target_type: "review", target_id: id} <- activities, do: id),
        viewer_id
      )

    albums =
      activities
      |> Enum.map(&feed_album_id(&1, reviews))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> load_albums()

    Enum.flat_map(activities, fn a ->
      review = reviews[a.target_id]
      meta = completed_metadata(a, albums[feed_album_id(a, reviews)])

      if present?(meta["title"]) and (a.verb != "reviewed" or review != nil),
        do: [%{activity: a, metadata: meta, review: review}],
        else: []
    end)
  end

  defp feed_album_id(a, reviews) do
    meta = a.metadata || %{}

    meta["albumId"] ||
      case a.target_type do
        "album" -> a.target_id
        "review" -> reviews[a.target_id] && reviews[a.target_id].album_id
        _ -> nil
      end
  end

  defp load_albums([]), do: %{}

  defp load_albums(ids),
    do:
      from(al in Album,
        join: ar in assoc(al, :artist),
        where: al.id in ^ids,
        select: {al.id, %{al | artist: ar}}
      )
      |> Repo.all()
      |> Map.new()

  # o que já está no metadata vence; o álbum só preenche o que falta
  defp completed_metadata(a, album) do
    meta = Map.reject(a.metadata || %{}, fn {_k, v} -> not present?(v) end)

    if album,
      do: Map.merge(Map.new(album_meta(album), fn {k, v} -> {to_string(k), v} end), meta),
      else: meta
  end

  defp present?(v), do: (is_binary(v) and String.trim(v) != "") or is_number(v)

  # visitante (nil): só notas e resenhas recentes de todo mundo; favoritos e escutas ficam
  # para quem segue a pessoa
  def feed(nil, limit) do
    Repo.all(
      from(a in Activity,
        where: a.verb in ["rated", "reviewed"],
        order_by: [desc: a.inserted_at, desc: a.id],
        limit: ^max(1, min(limit, 100)),
        preload: [:actor]
      )
    )
  end

  def feed(user_id, limit) do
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
          from(u in User,
            left_join: f in Follow,
            on: f.followee_id == u.id,
            where: u.id not in ^skip,
            group_by: u.id,
            order_by: [desc: count(f.followee_id), asc: u.handle],
            limit: ^missing,
            select: u
          )
        )
      else
        []
      end

    friends_of_friends ++ popular
  end

  ## Amigos do álbum e compatibilidade

  @doc "Notas (0.5..5) que quem `user` segue deu ao álbum, da mais recente para a mais antiga."
  def friends_ratings(user, album_id) do
    from(f in Follow,
      join: r in Rating,
      on: r.user_id == f.followee_id and r.album_id == ^album_id,
      join: u in assoc(f, :followee),
      where: f.follower_id == ^user.id,
      order_by: [desc: r.updated_at, desc: r.id],
      select: %{user: u, rating: r.value}
    )
    |> Repo.all()
    |> Enum.map(&%{&1 | rating: &1.rating / 2})
  end

  @doc """
  Compatibilidade pelas notas em comum (guardadas de 1 a 10). `score` 0..100 =
  100 * (1 - diferença média / 9); nil com menos de 3 álbuns em comum.
  `shared`: até 6 álbuns que os dois avaliaram com 4 estrelas ou mais.
  """
  def compatibility(%User{} = me, %User{} = other) do
    pairs =
      Repo.all(
        from(a in Rating,
          join: b in Rating,
          on: b.album_id == a.album_id and b.user_id == ^other.id,
          join: al in assoc(a, :album),
          join: ar in assoc(al, :artist),
          where: a.user_id == ^me.id,
          select: {%{al | artist: ar}, a.value, b.value}
        )
      )

    common = length(pairs)

    score =
      if common >= 3 do
        diff = pairs |> Enum.map(fn {_, a, b} -> abs(a - b) end) |> Enum.sum()
        round(100 * (1 - diff / common / 9))
      end

    shared =
      pairs
      |> Enum.filter(fn {_, a, b} -> a >= 8 and b >= 8 end)
      |> Enum.sort_by(fn {_, a, b} -> -(a + b) end)
      |> Enum.take(6)
      |> Enum.map(&elem(&1, 0))

    %{score: score, common: common, shared: shared}
  end
end

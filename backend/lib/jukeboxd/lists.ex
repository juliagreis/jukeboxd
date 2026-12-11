defmodule Jukeboxd.Lists do
  @moduledoc "Listas de álbuns: CRUD, itens, ordenação, curtidas e seguidores."

  import Ecto.Query

  alias Ecto.Changeset
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.{Catalog, Repo, Social}
  alias Jukeboxd.Lists.{List, ListFollow, ListItem, ListLike}

  # O índice único (list_id, position) é checado linha a linha, então a
  # reordenação afasta todas as posições antes de gravar as novas.
  @position_shift 100_000
  @max_items_per_list 100
  @max_lists_per_user 100

  ## Consulta

  @doc """
  Até 4 capas de álbum por lista, na ordem da lista, para o mosaico do cartão (uma consulta só).
  Devolve `%{list_id => [url]}`; listas sem álbum com capa ficam de fora.
  """
  def preview_covers([]), do: %{}

  def preview_covers(list_ids) do
    ranked =
      from(i in ListItem,
        join: a in assoc(i, :album),
        where:
          i.list_id in ^list_ids and not is_nil(a.cover_url) and
            not like(a.cover_url, "%placeholder%"),
        select: %{
          list_id: i.list_id,
          cover: a.cover_url,
          rank: over(row_number(), partition_by: i.list_id, order_by: i.position)
        }
      )

    from(r in subquery(ranked), where: r.rank <= 4, order_by: [r.list_id, r.rank])
    |> Repo.all()
    |> Enum.group_by(& &1.list_id, & &1.cover)
  end

  def list_visible(user, params) do
    base = from(l in List)

    query =
      case {user, params["filter"]} do
        {nil, f} when f in ["mine", "following"] -> where(base, [l], false)
        {u, "following"} -> followed_query(u.id, u)
        {nil, _} -> where(base, [l], l.is_public)
        {u, "mine"} -> where(base, [l], l.user_id == ^u.id)
        {u, _} -> where(base, [l], l.is_public or l.user_id == ^u.id)
      end

    query =
      if params["filter"] == "popular",
        do: order_by(query, [l], desc: l.likes_count, desc: l.inserted_at),
        else: order_by(query, [l], desc: l.inserted_at)

    Repo.all(query)
  end

  @doc "Listas que `user_id` segue e que `viewer` pode ver (públicas ou dele), mais recentes primeiro."
  def followed_by(user_id, viewer), do: Repo.all(followed_query(user_id, viewer))

  defp followed_query(user_id, viewer) do
    from(l in List,
      join: f in ListFollow,
      on: f.list_id == l.id,
      where: f.user_id == ^user_id,
      order_by: [desc: f.inserted_at, desc: l.id]
    )
    |> visible_to(viewer)
  end

  defp visible_to(query, nil), do: where(query, [l], l.is_public)
  defp visible_to(query, v), do: where(query, [l], l.is_public or l.user_id == ^v.id)

  @doc "Listas de um usuário: o dono vê todas, os outros só as públicas."
  def list_for_user(owner_id, viewer) do
    base = from(l in List, where: l.user_id == ^owner_id, order_by: [desc: l.inserted_at])
    query = if viewer && viewer.id == owner_id, do: base, else: where(base, [l], l.is_public)
    Repo.all(query)
  end

  def search_visible(query, user, limit \\ 30, page \\ 1, sort \\ "popular") do
    pattern = "%" <> String.replace(query || "", ["\\", "%", "_"], fn c -> "\\" <> c end) <> "%"
    {limit, offset} = Jukeboxd.Pagination.limit_offset(%{"limit" => limit, "page" => page})
    ordering = list_search_order(sort)

    visible =
      case user do
        nil -> where(List, [l], l.is_public)
        viewer -> where(List, [l], l.is_public or l.user_id == ^viewer.id)
      end

    Repo.all(
      from(l in visible,
        where: ilike(l.title, ^pattern) or ilike(l.description, ^pattern),
        order_by: ^ordering,
        limit: ^limit,
        offset: ^offset
      )
    )
  end

  defp list_search_order("recent"), do: [desc: :inserted_at, asc: :title]
  defp list_search_order("title"), do: [asc: :title]
  defp list_search_order(_), do: [desc: :likes_count, desc: :inserted_at]

  @doc "Busca uma lista respeitando a visibilidade; lista privada alheia dá `:not_found`."
  def fetch(id, user) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %List{} = list <- Repo.get(List, uuid),
         true <- visible?(list, user) do
      {:ok, list}
    else
      _ -> {:error, :not_found}
    end
  end

  defp visible?(%List{is_public: true}, _user), do: true
  defp visible?(%List{user_id: uid}, %{id: uid}), do: true
  defp visible?(_list, _user), do: false

  def liked?(%List{}, nil), do: false

  def liked?(%List{id: list_id}, user),
    do: Repo.exists?(from(x in ListLike, where: x.list_id == ^list_id and x.user_id == ^user.id))

  def following?(%List{}, nil), do: false

  def following?(%List{id: list_id}, user),
    do:
      Repo.exists?(from(x in ListFollow, where: x.list_id == ^list_id and x.user_id == ^user.id))

  @doc "Itens da lista em ordem, com álbum e artista."
  def list_items(%List{id: list_id}) do
    Repo.all(
      from(i in ListItem,
        join: a in assoc(i, :album),
        join: ar in assoc(a, :artist),
        where: i.list_id == ^list_id,
        order_by: i.position,
        select: {i, a, ar}
      )
    )
  end

  ## Escrita da lista

  def create(user, attrs) do
    Repo.transaction(fn ->
      Repo.one!(from(u in User, where: u.id == ^user.id, lock: "FOR UPDATE"))
      list_count = Repo.aggregate(from(l in List, where: l.user_id == ^user.id), :count)

      if list_count >= @max_lists_per_user do
        changeset =
          %List{user_id: user.id}
          |> changeset(attrs)
          |> Changeset.add_error(:title, "você já atingiu o limite de 100 listas")

        Repo.rollback(changeset)
      end

      case %List{user_id: user.id} |> changeset(attrs) |> Repo.insert() do
        {:ok, list} ->
          maybe_record_list_created(user, list)
          list

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  defp maybe_record_list_created(user, %List{is_public: true} = list) do
    {:ok, _} = Social.record(user, :created_list, :list, list.id, %{title: list.title})
  end

  defp maybe_record_list_created(_user, _list), do: :ok

  def update(%List{user_id: id} = list, user, attrs) when id == user.id do
    Repo.transaction(fn ->
      case list |> changeset(attrs) |> Repo.update() do
        {:ok, updated} ->
          sync_activity(user, list, updated)
          updated

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  def update(_list, _user, _attrs), do: {:error, :forbidden}

  @doc "Define (ou remove, com nil) a capa da lista; só o dono."
  def set_cover(%List{user_id: id} = list, user, cover_url) when id == user.id do
    list |> Changeset.change(cover_url: cover_url) |> Repo.update()
  end

  def set_cover(_list, _user, _cover_url), do: {:error, :forbidden}

  def delete(%List{user_id: id} = list, user) when id == user.id do
    Repo.transaction(fn ->
      Repo.delete!(list)
      Social.unrecord(user, :created_list, :list, list.id)
    end)
    |> to_ok()
  end

  def delete(_list, _user), do: {:error, :forbidden}

  # lista privada não aparece no feed; tornar pública cria a atividade e privada remove
  defp sync_activity(user, %{is_public: false}, %{is_public: true} = new) do
    {:ok, _} = Social.record(user, :created_list, :list, new.id, %{title: new.title})
  end

  defp sync_activity(user, %{is_public: true}, %{is_public: false} = new),
    do: Social.unrecord(user, :created_list, :list, new.id)

  defp sync_activity(user, %{is_public: true, title: old}, %{is_public: true, title: title} = new)
       when old != title,
       do: Social.merge_metadata(user, :created_list, :list, new.id, %{title: title})

  defp sync_activity(_user, _old, _new), do: :ok

  ## Itens

  def add_item(%List{id: list_id, user_id: owner}, user, attrs) when owner == user.id do
    with {:ok, album} <- Catalog.fetch_album(attrs["albumId"]) do
      Repo.transaction(fn -> do_add_item(list_id, owner, album, attrs) end)
    end
  end

  def add_item(_list, _user, _attrs), do: {:error, :forbidden}

  defp do_add_item(list_id, owner_id, album, attrs) do
    Repo.one(from(l in List, where: l.id == ^list_id, lock: "FOR UPDATE"))
    item_count = Repo.aggregate(from(i in ListItem, where: i.list_id == ^list_id), :count)

    if item_count >= @max_items_per_list do
      changeset =
        %ListItem{}
        |> Changeset.change()
        |> Changeset.add_error(:album_id, "uma lista pode ter no máximo 100 itens")

      Repo.rollback(changeset)
    end

    last = Repo.aggregate(from(i in ListItem, where: i.list_id == ^list_id), :max, :position)

    result =
      %ListItem{list_id: list_id, album_id: album.id, position: (last || 0) + 1}
      |> Changeset.cast(%{"note" => attrs["note"]}, [:note])
      |> Changeset.validate_length(:note, max: 500)
      |> Changeset.unique_constraint(:album_id,
        name: :list_items_list_id_album_id_index,
        message: "já está na lista"
      )
      |> Changeset.unique_constraint(:position,
        name: :list_items_list_id_position_index,
        message: "tente novamente"
      )
      |> Repo.insert()

    case result do
      {:ok, item} ->
        refresh_counts(list_id)
        notify_followers(list_id, owner_id, album.id)
        item

      {:error, changeset} ->
        Repo.rollback(changeset)
    end
  end

  def remove_item(%List{id: list_id, user_id: owner}, user, item_id) when owner == user.id do
    case Ecto.UUID.cast(item_id) do
      {:ok, uuid} ->
        Repo.transaction(fn ->
          Repo.delete_all(from(i in ListItem, where: i.id == ^uuid and i.list_id == ^list_id))
          refresh_counts(list_id)
        end)
        |> to_ok()

      :error ->
        {:error, :not_found}
    end
  end

  def remove_item(_list, _user, _item_id), do: {:error, :forbidden}

  @doc "Reordena de forma atômica. `ids` deve conter exatamente os itens da lista."
  def reorder_items(%List{id: list_id, user_id: owner}, user, ids)
      when owner == user.id and is_list(ids) do
    ids = Enum.map(ids, &normalize_id/1)
    current = Repo.all(from(i in ListItem, where: i.list_id == ^list_id, select: i.id))

    if Enum.sort(ids) == Enum.sort(current) do
      apply_item_order(list_id, ids)
    else
      {:error, :invalid_order}
    end
  end

  def reorder_items(_list, _user, _ids), do: {:error, :forbidden}

  defp apply_item_order(list_id, ids) do
    Repo.transaction(fn ->
      Repo.update_all(
        from(i in ListItem, where: i.list_id == ^list_id),
        inc: [position: @position_shift]
      )

      ids
      |> Enum.with_index(1)
      |> Enum.each(fn {id, position} ->
        Repo.update_all(
          from(i in ListItem, where: i.id == ^id and i.list_id == ^list_id),
          set: [position: position]
        )
      end)
    end)
    |> to_ok()
  end

  defp normalize_id(id) when is_binary(id), do: String.downcase(id)
  defp normalize_id(_other), do: nil

  ## Curtidas e seguidores

  def like(list, user) do
    Repo.transaction(fn ->
      Repo.insert!(%ListLike{list_id: list.id, user_id: user.id}, on_conflict: :nothing)
      refresh_counts(list.id)
    end)
    |> to_ok()
  end

  def unlike(list, user) do
    Repo.transaction(fn ->
      Repo.delete_all(from(x in ListLike, where: x.list_id == ^list.id and x.user_id == ^user.id))
      refresh_counts(list.id)
    end)
    |> to_ok()
  end

  def likers(%List{id: list_id}),
    do:
      Repo.all(
        from(x in ListLike,
          join: u in assoc(x, :user),
          where: x.list_id == ^list_id,
          order_by: [desc: x.inserted_at],
          select: u
        )
      )

  def follow(list, user) do
    Repo.insert(%ListFollow{list_id: list.id, user_id: user.id}, on_conflict: :nothing)
    |> to_ok()
  end

  def unfollow(list, user) do
    Repo.delete_all(from(x in ListFollow, where: x.list_id == ^list.id and x.user_id == ^user.id))
    |> to_ok()
  end

  ## Internos

  # Só lista pública avisa: seguidor de lista privada nem deveria ver o que entra nela.
  defp notify_followers(list_id, owner_id, album_id) do
    if Repo.exists?(from(l in List, where: l.id == ^list_id and l.is_public)) do
      from(f in ListFollow, where: f.list_id == ^list_id, select: f.user_id)
      |> Repo.all()
      |> Enum.each(
        &Social.notify("list_item", owner_id, &1, nil, %{list_id: list_id, album_id: album_id})
      )
    end
  end

  # Recalcula os contadores a partir das tabelas, então nunca ficam fora de sincronia.
  defp refresh_counts(list_id) do
    from(l in List,
      where: l.id == ^list_id,
      update: [
        set: [
          items_count: fragment("(SELECT count(*) FROM list_items WHERE list_id = ?)", l.id),
          likes_count: fragment("(SELECT count(*) FROM list_likes WHERE list_id = ?)", l.id)
        ]
      ]
    )
    |> Repo.update_all([])
  end

  defp changeset(list, attrs),
    do:
      Changeset.cast(list, attrs, [:title, :description, :is_public, :kind, :ranked])
      |> Changeset.validate_required([:title])
      |> Changeset.update_change(:title, &String.trim/1)
      |> Changeset.validate_length(:title, min: 2, max: 160)
      |> Changeset.update_change(:description, fn description ->
        if is_binary(description), do: String.trim(description), else: description
      end)
      |> Changeset.validate_length(:description, max: 1000)

  defp to_ok({:ok, _}), do: :ok
  defp to_ok({:error, _} = error), do: error
  defp to_ok({count, _}) when is_integer(count), do: :ok
end

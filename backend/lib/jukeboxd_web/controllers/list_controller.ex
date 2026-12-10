defmodule JukeboxdWeb.ListController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Lists}
  alias JukeboxdWeb.{AvatarStorage, Serializers}

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/lists?filter=all|mine|popular"
  def index(conn, params) do
    lists = Lists.list_visible(conn.assigns.current_user, params)
    json(conn, %{data: serialize_all(lists)})
  end

  @doc "GET /api/users/:handle/lists"
  def by_user(conn, %{"handle" => handle}) do
    case Accounts.get_user_by_handle(handle) do
      %{} = owner -> json(conn, by_user_data(owner, conn.assigns.current_user))
      nil -> {:error, :not_found}
    end
  end

  @doc false
  def by_user_data(owner, viewer),
    do: %{data: owner.id |> Lists.list_for_user(viewer) |> serialize_all()}

  @doc "GET /api/users/:handle/followed-lists: listas que a pessoa segue (só as visíveis para quem pede)"
  def followed_by_user(conn, %{"handle" => handle}) do
    case Accounts.get_user_by_handle(handle) do
      %{} = user -> json(conn, followed_data(user, conn.assigns.current_user))
      nil -> {:error, :not_found}
    end
  end

  @doc false
  def followed_data(user, viewer),
    do: %{data: user.id |> Lists.followed_by(viewer) |> serialize_all()}

  @doc "GET /api/lists/:id: detalhe com os itens ordenados"
  def show(conn, %{"id" => id}) do
    with {:ok, list} <- Lists.fetch(id, conn.assigns.current_user) do
      items =
        list
        |> Lists.list_items()
        |> Enum.map(fn {item, album, artist} ->
          %{
            id: item.id,
            position: item.position,
            note: item.note,
            album: Serializers.album(%{album | artist: artist})
          }
        end)

      owner = Accounts.get_user(list.user_id)

      json(conn, %{
        data:
          [list]
          |> serialize_all()
          |> hd()
          |> Map.put(:user, Serializers.user(owner))
          |> Map.put(:items, items)
          |> Map.put(:liked, Lists.liked?(list, conn.assigns.current_user))
          |> Map.put(:following, Lists.following?(list, conn.assigns.current_user))
      })
    end
  end

  def create(conn, params) do
    with {:ok, list} <- Lists.create(conn.assigns.current_user, normalize_params(params)) do
      conn |> put_status(:created) |> json(%{data: serialize(list)})
    end
  end

  def update(conn, %{"id" => id} = params) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user),
         {:ok, list} <- Lists.update(list, user, normalize_params(params)) do
      json(conn, %{data: serialize(list)})
    end
  end

  def delete(conn, %{"id" => id}) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user),
         :ok <- Lists.delete(list, user) do
      send_resp(conn, :no_content, "")
    end
  end

  @doc "POST /api/lists/:id/cover: multipart com campo `cover` (mesma validação do avatar)."
  def upload_cover(conn, %{"id" => id, "cover" => %Plug.Upload{} = upload}) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user),
         :ok <- ensure_owner(list, user),
         {:ok, url} <- AvatarStorage.store(upload) do
      replace_cover(conn, list, user, url)
    end
  end

  def upload_cover(conn, %{"id" => id}) do
    with {:ok, list} <- Lists.fetch(id, conn.assigns.current_user),
         :ok <- ensure_owner(list, conn.assigns.current_user),
         do: {:error, :invalid_avatar}
  end

  @doc "DELETE /api/lists/:id/cover"
  def remove_cover(conn, %{"id" => id}) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user) do
      replace_cover(conn, list, user, nil)
    end
  end

  defp ensure_owner(list, user),
    do: if(list.user_id == user.id, do: :ok, else: {:error, :forbidden})

  defp replace_cover(conn, list, user, url) do
    case Lists.set_cover(list, user, url) do
      {:ok, updated} ->
        AvatarStorage.delete_old(list.cover_url)
        json(conn, %{data: serialize(updated)})

      {:error, reason} ->
        AvatarStorage.delete_old(url)
        {:error, reason}
    end
  end

  def add_item(conn, %{"id" => id} = params) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user),
         {:ok, item} <- Lists.add_item(list, user, params) do
      conn |> put_status(:created) |> json(%{data: %{id: item.id, position: item.position}})
    end
  end

  def remove_item(conn, %{"id" => id, "item_id" => item_id}) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user),
         :ok <- Lists.remove_item(list, user, item_id) do
      send_resp(conn, :no_content, "")
    end
  end

  @doc "PUT /api/lists/:id/items/order  {itemIds: [...]}"
  def reorder_items(conn, %{"id" => id, "itemIds" => ids}) when is_list(ids) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user),
         :ok <- Lists.reorder_items(list, user, ids) do
      send_resp(conn, :no_content, "")
    end
  end

  def reorder_items(_conn, _params), do: {:error, :invalid_order}

  def like(conn, %{"id" => id}), do: toggle(conn, id, &Lists.like/2, true)
  def unlike(conn, %{"id" => id}), do: toggle(conn, id, &Lists.unlike/2, false)
  def follow(conn, %{"id" => id}), do: toggle(conn, id, &Lists.follow/2, true)
  def unfollow(conn, %{"id" => id}), do: toggle(conn, id, &Lists.unfollow/2, false)

  defp toggle(conn, id, fun, value) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch(id, user),
         :ok <- fun.(list, user) do
      json(conn, %{data: %{active: value}})
    end
  end

  # O cliente envia `isPublic` (camelCase); o changeset lê `is_public`.
  defp normalize_params(%{"isPublic" => value} = params) do
    params |> Map.delete("isPublic") |> Map.put_new("is_public", value)
  end

  defp normalize_params(params), do: params

  @doc "Serializa listas com `covers` (até 4 capas de álbum) para o mosaico quando não há capa própria."
  def serialize_all(lists) do
    covers = lists |> Enum.map(& &1.id) |> Lists.preview_covers()
    Enum.map(lists, &(&1 |> serialize() |> Map.put(:covers, Map.get(covers, &1.id, []))))
  end

  defp serialize(list),
    do: %{
      id: list.id,
      title: list.title,
      description: list.description,
      isPublic: list.is_public,
      kind: list.kind,
      ranked: list.ranked,
      cover: list.cover_url,
      likesCount: list.likes_count,
      itemsCount: list.items_count,
      userId: list.user_id
    }
end

defmodule Jukeboxd.Lists do
  @moduledoc "Listas de álbuns criadas pelos usuários."

  import Ecto.Query, warn: false

  alias Jukeboxd.{Catalog, Repo}
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Lists.{AlbumList, ListItem}

  @preloads [:user, items: [album: :artist]]

  def list_lists, do: Repo.all(lists_query())

  def list_lists_by_user(user_id) do
    lists_query() |> where([l], l.user_id == ^user_id) |> Repo.all()
  end

  # shortcut: no máximo 100 resultados, trocar por paginação se o acervo crescer
  def search_lists(q) do
    pattern = Catalog.like_pattern(q)

    lists_query()
    |> where([l], ilike(l.title, ^pattern) or ilike(l.description, ^pattern))
    |> limit(100)
    |> Repo.all()
  end

  def fetch_list(id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %AlbumList{} = list <- Repo.get(AlbumList, uuid) do
      {:ok, Repo.preload(list, @preloads)}
    else
      _ -> {:error, :not_found}
    end
  end

  def fetch_owned_list(%User{id: user_id}, id) do
    with {:ok, list} <- fetch_list(id) do
      if list.user_id == user_id, do: {:ok, list}, else: {:error, :forbidden}
    end
  end

  def create_list(%User{} = user, attrs) do
    with {:ok, list} <-
           %AlbumList{user_id: user.id} |> AlbumList.changeset(attrs) |> Repo.insert() do
      {:ok, Repo.preload(list, @preloads)}
    end
  end

  def update_list(%User{} = user, id, attrs) do
    with {:ok, list} <- fetch_owned_list(user, id) do
      list |> AlbumList.changeset(attrs) |> Repo.update()
    end
  end

  def delete_list(%User{} = user, id) do
    with {:ok, list} <- fetch_owned_list(user, id), do: Repo.delete(list)
  end

  def change_list(%AlbumList{} = list, attrs \\ %{}), do: AlbumList.changeset(list, attrs)

  @doc "Idempotente: adicionar o mesmo álbum duas vezes não gera erro nem duplicata."
  def add_album(%User{} = user, list_id, album_id) do
    with {:ok, list} <- fetch_owned_list(user, list_id),
         {:ok, album} <- Catalog.fetch_album(album_id),
         {:ok, _item} <-
           Repo.insert(%ListItem{list_id: list.id, album_id: album.id},
             on_conflict: :nothing,
             conflict_target: [:list_id, :album_id]
           ) do
      fetch_list(list.id)
    end
  end

  def remove_album(%User{} = user, list_id, album_id) do
    with {:ok, list} <- fetch_owned_list(user, list_id),
         {:ok, album} <- Catalog.fetch_album(album_id) do
      Repo.delete_all(
        from i in ListItem, where: i.list_id == ^list.id and i.album_id == ^album.id
      )

      fetch_list(list.id)
    end
  end

  defp lists_query do
    from l in AlbumList, order_by: [desc: l.inserted_at, asc: l.id], preload: ^@preloads
  end
end

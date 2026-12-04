defmodule Jukeboxd.Library do
  @moduledoc "Biblioteca pessoal do usuário: favoritos e diário de escuta."

  import Ecto.Query, warn: false

  alias Jukeboxd.{Catalog, Repo}
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.Album
  alias Jukeboxd.Library.{DiaryEntry, Favorite}
  alias Jukeboxd.Lists.AlbumList
  alias Jukeboxd.Reviews.{Rating, Review}

  ## Favoritos

  def favorited?(user_id, album_id) do
    Repo.exists?(from f in Favorite, where: f.user_id == ^user_id and f.album_id == ^album_id)
  end

  @doc "Idempotente: favoritar duas vezes não gera erro nem duplicata."
  def add_favorite(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      {:ok, _} =
        Repo.insert(%Favorite{user_id: user.id, album_id: album.id},
          on_conflict: :nothing,
          conflict_target: [:user_id, :album_id]
        )

      {:ok, album}
    end
  end

  def remove_favorite(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      Repo.delete_all(
        from f in Favorite, where: f.user_id == ^user.id and f.album_id == ^album.id
      )

      {:ok, album}
    end
  end

  def list_favorites(user_id) do
    Repo.all(
      from a in Album,
        join: f in Favorite,
        on: f.album_id == a.id,
        join: ar in assoc(a, :artist),
        where: f.user_id == ^user_id,
        order_by: [desc: f.inserted_at, asc: f.id],
        preload: [artist: ar]
    )
  end

  ## Diário de escuta

  def today, do: DiaryEntry.today()

  @doc "Registra uma escuta. O mesmo álbum pode ser registrado várias vezes (reescuta)."
  def log_entry(%User{} = user, album_id, attrs) do
    with {:ok, album} <- Catalog.fetch_album(album_id),
         {:ok, entry} <-
           %DiaryEntry{user_id: user.id, album_id: album.id}
           |> DiaryEntry.changeset(attrs)
           |> Repo.insert() do
      {:ok, get_diary_entry!(entry.id)}
    end
  end

  def delete_entry(%User{id: user_id}, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %DiaryEntry{} = entry <- Repo.get(DiaryEntry, uuid) do
      if entry.user_id == user_id, do: Repo.delete(entry), else: {:error, :forbidden}
    else
      _ -> {:error, :not_found}
    end
  end

  def list_diary(user_id) do
    diary_query()
    |> where([e], e.user_id == ^user_id)
    |> order_by([e], desc: e.listened_on, desc: e.inserted_at, asc: e.id)
    |> Repo.all()
  end

  defp get_diary_entry!(id), do: diary_query() |> where([e], e.id == ^id) |> Repo.one!()

  defp diary_query do
    from e in DiaryEntry,
      join: a in Album,
      on: a.id == e.album_id,
      join: ar in assoc(a, :artist),
      left_join: rt in Rating,
      on: rt.user_id == e.user_id and rt.album_id == e.album_id,
      select: %{entry: e, album: a, artist: ar, rating: rt.value}
  end

  ## Contadores do perfil

  def counts(user_id) do
    %{
      diary: Repo.aggregate(from(d in DiaryEntry, where: d.user_id == ^user_id), :count),
      reviews: Repo.aggregate(from(r in Review, where: r.user_id == ^user_id), :count),
      favorites: Repo.aggregate(from(f in Favorite, where: f.user_id == ^user_id), :count),
      lists: Repo.aggregate(from(l in AlbumList, where: l.user_id == ^user_id), :count)
    }
  end
end

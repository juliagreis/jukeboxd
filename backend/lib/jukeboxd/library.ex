defmodule Jukeboxd.Library do
  @moduledoc "Biblioteca pessoal do usuário: favoritos e diário de escuta."

  import Ecto.Query, warn: false

  alias Ecto.Multi
  alias Jukeboxd.{Catalog, Repo, Social}
  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.Album
  alias Jukeboxd.Library.{DiaryEntry, Favorite}
  alias Jukeboxd.Reviews.{Rating, Review}

  ## Favoritos

  def favorited?(user_id, album_id) do
    Repo.exists?(from(f in Favorite, where: f.user_id == ^user_id and f.album_id == ^album_id))
  end

  @doc "Idempotente: favoritar duas vezes não gera erro, duplicata nem atividade repetida."
  def add_favorite(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      already? = favorited?(user.id, album.id)

      {:ok, _} =
        Repo.transaction(fn ->
          Repo.insert!(%Favorite{user_id: user.id, album_id: album.id},
            on_conflict: :nothing,
            conflict_target: {:unsafe_fragment, "(user_id, album_id) WHERE album_id IS NOT NULL"}
          )

          unless already? do
            {:ok, _} = Social.record(user, :favorited, :album, album.id, Social.album_meta(album))
          end
        end)

      {:ok, album}
    end
  end

  def remove_favorite(%User{} = user, album_id) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      {:ok, _} =
        Repo.transaction(fn ->
          Repo.delete_all(
            from(f in Favorite, where: f.user_id == ^user.id and f.album_id == ^album.id)
          )

          Social.unrecord(user, :favorited, :album, album.id)
        end)

      :ok
    end
  end

  def list_favorites(user_id) do
    Repo.all(
      from(a in Album,
        join: f in Favorite,
        on: f.album_id == a.id,
        join: ar in assoc(a, :artist),
        where: f.user_id == ^user_id,
        order_by: [desc: f.inserted_at],
        preload: [artist: ar]
      )
    )
  end

  ## Diário de escuta

  @doc "Registra uma escuta. O mesmo álbum pode ser registrado várias vezes (reescuta)."
  def log_entry(%User{} = user, album_id, attrs) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      changeset = DiaryEntry.changeset(%DiaryEntry{user_id: user.id, album_id: album.id}, attrs)

      Multi.new()
      |> Multi.insert(:entry, changeset)
      |> Multi.run(:activity, fn _repo, %{entry: entry} ->
        meta =
          album
          |> Social.album_meta()
          |> Map.merge(%{listenedOn: Date.to_iso8601(entry.listened_on), note: entry.note})

        Social.record(user, :logged, :diary_entry, entry.id, meta)
      end)
      |> Repo.transaction()
      |> case do
        {:ok, %{entry: entry}} -> {:ok, get_diary_entry!(entry.id)}
        {:error, _step, reason, _changes} -> {:error, reason}
      end
    end
  end

  def delete_entry(%User{id: user_id} = user, id) do
    with {:ok, uuid} <- Ecto.UUID.cast(id),
         %DiaryEntry{user_id: ^user_id} = entry <- Repo.get(DiaryEntry, uuid),
         {:ok, _} <-
           Repo.transaction(fn ->
             Repo.delete!(entry)
             Social.unrecord(user, :logged, :diary_entry, entry.id)
           end) do
      :ok
    else
      _ -> {:error, :not_found}
    end
  end

  def list_diary(user_id, limit \\ 100) do
    diary_query()
    |> where([e], e.user_id == ^user_id)
    |> order_by([e], desc: e.listened_on, desc: e.inserted_at)
    |> limit(^limit)
    |> Repo.all()
  end

  defp get_diary_entry!(id), do: diary_query() |> where([e], e.id == ^id) |> Repo.one!()

  defp diary_query do
    from(e in DiaryEntry,
      join: a in Album,
      on: a.id == e.album_id,
      join: ar in assoc(a, :artist),
      left_join: rt in Rating,
      on: rt.user_id == e.user_id and rt.album_id == e.album_id,
      select: %{entry: e, album: a, artist: ar, rating: rt.value}
    )
  end

  ## Contadores do perfil

  def counts(user_id) do
    %{
      diary: Repo.aggregate(from(d in DiaryEntry, where: d.user_id == ^user_id), :count),
      reviews: Repo.aggregate(from(r in Review, where: r.user_id == ^user_id), :count),
      favorites: Repo.aggregate(from(f in Favorite, where: f.user_id == ^user_id), :count)
    }
  end
end

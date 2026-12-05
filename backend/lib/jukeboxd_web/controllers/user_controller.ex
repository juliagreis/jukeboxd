defmodule JukeboxdWeb.UserController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Library, Reviews}
  alias JukeboxdWeb.Serializers
  alias JukeboxdWeb.AvatarStorage

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/users/:handle"
  def show(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      viewer = conn.assigns.current_user
      counts = Library.counts(user.id)

      counts =
        Map.merge(counts, %{
          followers: length(Jukeboxd.Social.followers(user.id)),
          following: length(Jukeboxd.Social.following(user.id))
        })

      following = viewer && Jukeboxd.Social.following?(viewer.id, user.id)

      json(conn, %{
        data:
          user |> Serializers.user() |> Map.put(:counts, counts) |> Map.put(:following, following)
      })
    end
  end

  @doc "PATCH /api/me  {name, handle, bio, avatarUrl}"
  def update(conn, params) do
    attrs = Map.put_new(params, "avatar_url", params["avatarUrl"])

    with {:ok, user} <- Accounts.update_profile(conn.assigns.current_user, attrs) do
      json(conn, %{data: Serializers.me(user)})
    end
  end

  @doc "POST /api/me/avatar — multipart/form-data com campo `avatar`."
  def upload_avatar(conn, %{"avatar" => %Plug.Upload{} = upload}) do
    user = conn.assigns.current_user

    with {:ok, avatar_url} <- AvatarStorage.store(upload) do
      case Accounts.update_profile(user, %{"avatar_url" => avatar_url}) do
        {:ok, updated_user} ->
          AvatarStorage.delete_old(user.avatar_url)
          json(conn, %{data: Serializers.me(updated_user)})

        {:error, changeset} ->
          AvatarStorage.delete_old(avatar_url)
          {:error, changeset}
      end
    end
  end

  def upload_avatar(_conn, _params), do: {:error, :invalid_avatar}

  @doc "GET /api/users/:handle/diary"
  def diary(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      album_entries = user.id |> Library.list_diary() |> Enum.map(&Serializers.diary_entry/1)

      track_entries =
        user.id |> Library.list_track_diary() |> Enum.map(&Serializers.track_diary_entry/1)

      entries = Enum.sort_by(album_entries ++ track_entries, & &1.date, :desc)
      json(conn, %{data: entries})
    end
  end

  @doc "GET /api/users/:handle/reviews"
  def reviews(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle) do
      entries = Reviews.list_reviews_by_user(user.id, params, viewer_id(conn))

      json(conn, %{
        data:
          Enum.map(entries, fn entry ->
            if entry.review.track_id,
              do: Serializers.track_review(entry),
              else: Serializers.review(entry)
          end)
      })
    end
  end

  @doc "GET /api/users/:handle/favorites"
  def favorites(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      json(conn, %{data: user.id |> Library.list_favorites() |> Enum.map(&Serializers.album/1)})
    end
  end

  defp fetch_user(handle) do
    case Accounts.get_user_by_handle(handle) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end

  defp viewer_id(conn), do: conn.assigns.current_user && conn.assigns.current_user.id
end

defmodule JukeboxdWeb.UserController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Library, Pagination, Reviews}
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
      mode = user.showcase_mode || "latest_rated"
      {showcase_label, showcase_album} = Library.showcase_album(user.id, mode)

      showcase = %{
        mode: mode,
        label: showcase_label,
        album: showcase_album && Serializers.album(showcase_album)
      }

      json(conn, %{
        data:
          user
          |> Serializers.user()
          |> Map.put(:counts, counts)
          |> Map.put(:following, following)
          |> Map.put(:showcase, showcase)
      })
    end
  end

  @doc "PATCH /api/me  {name, handle, bio, avatarUrl, showcaseMode}"
  def update(conn, params) do
    # Só altera o avatar quando o cliente envia `avatarUrl`; sem isso, editar nome/handle/bio
    # gravaria `avatar_url: nil` e apagaria a foto atual.
    attrs =
      params
      |> maybe_rename("avatarUrl", "avatar_url")
      |> maybe_rename("showcaseMode", "showcase_mode")

    with {:ok, user} <- Accounts.update_profile(conn.assigns.current_user, attrs) do
      json(conn, %{data: Serializers.me(user)})
    end
  end

  defp maybe_rename(params, from, to) do
    if Map.has_key?(params, from), do: Map.put_new(params, to, params[from]), else: params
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

  @doc "GET /api/users/:handle/diary?page=&limit= — devolve `hasMore` para o \"carregar mais\""
  def diary(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle) do
      {limit, offset} = Pagination.limit_offset(params, 30)
      # busca limit + offset + 1 de cada origem; o item extra indica se há próxima página
      fetch = limit + offset + 1

      album_entries =
        user.id |> Library.list_diary(fetch) |> Enum.map(&Serializers.diary_entry/1)

      track_entries =
        user.id |> Library.list_track_diary(fetch) |> Enum.map(&Serializers.track_diary_entry/1)

      {page_entries, rest} =
        (album_entries ++ track_entries)
        |> Enum.sort_by(& &1.date, :desc)
        |> Enum.drop(offset)
        |> Enum.split(limit)

      json(conn, %{data: page_entries, hasMore: rest != []})
    end
  end

  @doc "GET /api/users/:handle/reviews"
  def reviews(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle) do
      viewer = viewer_id(conn)
      {limit, offset} = Pagination.limit_offset(params, 20)
      entries = Reviews.list_reviews_by_user(user.id, params, viewer)

      # uma consulta de 1 item logo após a página indica se há mais resenhas
      has_more =
        Reviews.list_reviews_by_user(
          user.id,
          %{"limit" => "1", "page" => Integer.to_string(offset + limit + 1)},
          viewer
        ) != []

      json(conn, %{
        hasMore: has_more,
        data:
          Enum.map(entries, fn entry ->
            if entry.review.track_id,
              do: Serializers.track_review(entry),
              else: Serializers.review(entry)
          end)
      })
    end
  end

  @doc "GET /api/users/:handle/ratings?sort=&genre=&minRating=&page=&limit="
  def ratings(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle) do
      result = Library.list_user_ratings(user.id, params)

      data =
        Enum.map(result.items, fn item ->
          Serializers.album(item.album, %{
            userRating: item.rating,
            ratedAt: item.rated_at,
            favorited: item.favorited,
            reviewed: item.reviewed
          })
        end)

      json(conn, %{
        data: data,
        genres: result.genres,
        total: result.total,
        hasMore: result.has_more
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

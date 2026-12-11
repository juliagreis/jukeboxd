defmodule JukeboxdWeb.UserController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Images, Library, Lists, Pagination, Parallel, Reviews, Social}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/users/:handle"
  def show(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      json(conn, %{data: show_data(user, conn.assigns.current_user)})
    end
  end

  @doc """
  GET /api/users/:handle/page: tudo que o perfil precisa ao abrir, numa resposta só. As seções
  rodam em paralelo; uma que falhar vem `null` e o resto aparece normalmente. As abas que carregam
  sob demanda (Spotify) e o "carregar mais" continuam usando os endpoints individuais.
  """
  def page(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      viewer = conn.assigns.current_user
      others = viewer != nil and viewer.id != user.id

      sections = [
        {:ratings, nil, fn -> ratings_data(user, %{"limit" => "100"}) end},
        {:diary, nil, fn -> diary_data(user, %{}) end},
        {:reviews, nil, fn -> reviews_data(user, viewer && viewer.id, %{}) end},
        {:favorites, nil, fn -> favorites_data(user) end},
        {:lists, nil, fn -> data(Serializers.lists(Lists.list_for_user(user.id, viewer))) end},
        {:followedLists, nil,
         fn -> data(Serializers.lists(Lists.followed_by(user.id, viewer))) end},
        {:followers, nil, fn -> data(Serializers.people(viewer, Social.followers(user.id))) end},
        {:following, nil, fn -> data(Serializers.people(viewer, Social.following(user.id))) end},
        {:compatibility, nil,
         fn ->
           if others, do: data(Serializers.compatibility(Social.compatibility(viewer, user)))
         end}
      ]

      json(conn, %{
        data: Map.merge(Parallel.run(sections), %{user: show_data(user, viewer)})
      })
    end
  end

  @doc false
  def show_data(user, viewer) do
    counts =
      Map.merge(Library.counts(user.id), %{
        followers: length(Social.followers(user.id)),
        following: length(Social.following(user.id))
      })

    {mode, showcase_label, showcase_album} = Library.showcase_album(user.id, user.showcase_mode)

    user
    |> Serializers.user()
    |> Map.put(:counts, counts)
    |> Map.put(:following, viewer && Social.following?(viewer.id, user.id))
    |> Map.put(:showcase, %{
      mode: mode,
      label: showcase_label,
      album: showcase_album && Serializers.album(showcase_album)
    })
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

  @doc "POST /api/me/avatar: multipart/form-data com campo `avatar`."
  def upload_avatar(conn, %{"avatar" => %Plug.Upload{} = upload}) do
    user = conn.assigns.current_user

    with {:ok, avatar_url} <- Images.store(upload) do
      case Accounts.update_profile(user, %{"avatar_url" => avatar_url}) do
        {:ok, updated_user} ->
          Images.delete(user.avatar_url)
          json(conn, %{data: Serializers.me(updated_user)})

        {:error, changeset} ->
          Images.delete(avatar_url)
          {:error, changeset}
      end
    end
  end

  def upload_avatar(_conn, _params), do: {:error, :invalid_avatar}

  @doc "GET /api/users/:handle/diary?page=&limit=: devolve `hasMore` para o \"carregar mais\""
  def diary(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle), do: json(conn, diary_data(user, params))
  end

  @doc false
  def diary_data(user, params) do
    {limit, offset} = Pagination.limit_offset(params, 30)
    # busca limit + offset + 1 de cada origem; o item extra indica se há próxima página
    fetch = limit + offset + 1

    album_entries = user.id |> Library.list_diary(fetch) |> Enum.map(&Serializers.diary_entry/1)

    track_entries =
      user.id |> Library.list_track_diary(fetch) |> Enum.map(&Serializers.track_diary_entry/1)

    {page_entries, rest} =
      (album_entries ++ track_entries)
      |> Enum.sort_by(& &1.date, :desc)
      |> Enum.drop(offset)
      |> Enum.split(limit)

    %{data: page_entries, hasMore: rest != []}
  end

  @doc "GET /api/users/:handle/reviews"
  def reviews(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle),
         do: json(conn, reviews_data(user, viewer_id(conn), params))
  end

  @doc false
  def reviews_data(user, viewer, params) do
    {limit, offset} = Pagination.limit_offset(params, 20)
    entries = Reviews.list_reviews_by_user(user.id, params, viewer)

    # uma consulta de 1 item logo após a página indica se há mais resenhas
    has_more =
      Reviews.list_reviews_by_user(
        user.id,
        %{"limit" => "1", "page" => Integer.to_string(offset + limit + 1)},
        viewer
      ) != []

    %{
      hasMore: has_more,
      data:
        Enum.map(entries, fn entry ->
          if entry.review.track_id,
            do: Serializers.track_review(entry),
            else: Serializers.review(entry)
        end)
    }
  end

  @doc "GET /api/users/:handle/ratings?sort=&genre=&minRating=&page=&limit="
  def ratings(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle), do: json(conn, ratings_data(user, params))
  end

  @doc false
  def ratings_data(user, params) do
    result = Library.list_user_ratings(user.id, params)

    %{
      data:
        Enum.map(result.items, fn item ->
          Serializers.album(item.album, %{
            userRating: item.rating,
            ratedAt: item.rated_at,
            favorited: item.favorited,
            reviewed: item.reviewed
          })
        end),
      genres: result.genres,
      total: result.total,
      hasMore: result.has_more
    }
  end

  @doc "GET /api/users/:handle/favorites"
  def favorites(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle), do: json(conn, favorites_data(user))
  end

  @doc false
  def favorites_data(user),
    do: %{data: user.id |> Library.list_favorites() |> Enum.map(&Serializers.album/1)}

  defp fetch_user(handle) do
    case Accounts.get_user_by_handle(handle) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end

  defp viewer_id(conn), do: conn.assigns.current_user && conn.assigns.current_user.id

  # as seções do perfil têm o mesmo formato das rotas individuais: `%{data: ...}`
  defp data(value), do: %{data: value}
end

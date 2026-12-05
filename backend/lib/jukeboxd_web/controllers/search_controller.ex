defmodule JukeboxdWeb.SearchController do
  use JukeboxdWeb, :controller
  alias Jukeboxd.Catalog
  alias Jukeboxd.{Accounts, Lists}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  def index(conn, params) do
    type = params["type"]
    limit = positive_integer(params["limit"], 30) |> min(100)
    page = positive_integer(params["page"], 1)
    query = params["q"] || ""
    sort = params["sort"] || "relevance"
    paged_params = Map.merge(params, %{"limit" => limit + 1, "page" => page})

    values =
      case type do
        "albums" ->
          albums = Catalog.search(Map.put(paged_params, "sort", album_sort(sort))).albums

          Enum.map(albums, &Serializers.album/1)

        "artists" ->
          artists =
            Catalog.list_artists(
              Map.merge(paged_params, %{"q" => query, "sort" => artist_sort(sort)})
            )

          Enum.map(artists, &Serializers.artist/1)

        "songs" ->
          Catalog.search_tracks(query, limit + 1, page, track_sort(sort))
          |> Enum.map(fn {track, album, artist} ->
            Map.merge(Serializers.track(track), %{
              id: track.id,
              albumId: album.id,
              album: Serializers.album(%{album | artist: artist})
            })
          end)

        "users" ->
          Accounts.search_users(query, limit + 1, page, user_sort(sort))
          |> Enum.map(&Serializers.user/1)

        "lists" ->
          Lists.search_visible(query, conn.assigns.current_user, limit + 1, page, list_sort(sort))
          |> Enum.map(&serialize_list/1)

        _ ->
          Catalog.search(paged_params).albums |> Enum.map(&Serializers.album/1)
      end

    has_more = length(values) > limit
    data = %{type_key(type) => Enum.take(values, limit)}

    json(conn, %{
      data: data,
      page: page,
      hasMore: has_more,
      nextCursor:
        if(has_more, do: Jukeboxd.Pagination.encode_cursor(%{"page" => page + 1}), else: nil)
    })
  end

  defp positive_integer(value, _default) when is_integer(value),
    do: max(1, min(value, 1_000_000))

  defp positive_integer(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {number, ""} -> max(1, min(number, 1_000_000))
      _ -> default
    end
  end

  defp positive_integer(_value, default), do: default

  defp type_key("albums"), do: :albums
  defp type_key("artists"), do: :artists
  defp type_key("songs"), do: :songs
  defp type_key("users"), do: :users
  defp type_key("lists"), do: :lists
  defp type_key(_), do: :albums

  defp album_sort("rating"), do: "rating"
  defp album_sort("year"), do: "year"
  defp album_sort(_), do: "title"
  defp artist_sort("year"), do: "recent"
  defp artist_sort(_), do: "name"
  defp track_sort("duration"), do: "duration"
  defp track_sort(_), do: "title"
  defp user_sort("recent"), do: "recent"
  defp user_sort(_), do: "name"
  defp list_sort("recent"), do: "recent"
  defp list_sort("title"), do: "title"
  defp list_sort(_), do: "popular"

  defp serialize_list(list),
    do: %{
      id: list.id,
      title: list.title,
      description: list.description,
      isPublic: list.is_public,
      kind: list.kind,
      ranked: list.ranked,
      likesCount: list.likes_count,
      itemsCount: list.items_count,
      userId: list.user_id
    }

  def sync(conn, %{"mbid" => mbid}) do
    with {:ok, album} <- Catalog.sync_release_group(mbid) do
      conn |> put_status(:created) |> json(%{data: Serializers.album(album)})
    end
  end
end

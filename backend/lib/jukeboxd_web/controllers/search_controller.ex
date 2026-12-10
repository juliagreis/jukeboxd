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

    values = fetch_results(type, conn, paged_params, query, sort, limit, page)
    has_more = length(values) > limit
    data = %{type_key(type) => Enum.take(values, limit)}

    importing =
      type in [nil, "albums", "artists", "songs"] and page == 1 and
        String.trim(query) != "" and Catalog.import_remote_search(query)

    json(conn, %{
      data: data,
      page: page,
      importing: importing,
      hasMore: has_more,
      nextCursor:
        if(has_more, do: Jukeboxd.Pagination.encode_cursor(%{"page" => page + 1}), else: nil)
    })
  end

  defp fetch_results("albums", _conn, paged_params, _query, sort, _limit, _page) do
    albums = Catalog.search(Map.put(paged_params, "sort", album_sort(sort))).albums
    Catalog.ensure_covers_async(albums)
    Enum.map(albums, &Serializers.album/1)
  end

  defp fetch_results("artists", _conn, paged_params, query, sort, _limit, _page) do
    Catalog.list_artists(Map.merge(paged_params, %{"q" => query, "sort" => artist_sort(sort)}))
    |> Enum.map(&Serializers.artist/1)
  end

  defp fetch_results("songs", _conn, _paged_params, query, sort, limit, page) do
    Catalog.search_tracks(query, limit + 1, page, track_sort(sort))
    |> Enum.map(fn {track, album, artist} ->
      Map.merge(Serializers.track(track), %{
        id: track.id,
        albumId: album.id,
        album: Serializers.album(%{album | artist: artist})
      })
    end)
  end

  defp fetch_results("users", _conn, _paged_params, query, sort, limit, page) do
    Accounts.search_users(query, limit + 1, page, user_sort(sort))
    |> Enum.map(&Serializers.user/1)
  end

  defp fetch_results("lists", conn, _paged_params, query, sort, limit, page) do
    Lists.search_visible(query, conn.assigns.current_user, limit + 1, page, list_sort(sort))
    |> Enum.map(&serialize_list/1)
  end

  defp fetch_results(_type, _conn, paged_params, _query, _sort, _limit, _page) do
    Catalog.search(paged_params).albums |> Enum.map(&Serializers.album/1)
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
  defp album_sort("title"), do: "title"
  defp album_sort(_), do: "relevance"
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

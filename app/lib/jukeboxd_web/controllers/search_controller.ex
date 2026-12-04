defmodule JukeboxdWeb.SearchController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Catalog, Lists}

  @tabs ~w(albums songs artists users lists)
  @sorts ~w(relevance rating year)

  def index(conn, params) do
    q = Catalog.clean(params["q"])
    genre = Catalog.clean(params["genre"])
    tab = if params["tab"] in @tabs, do: params["tab"], else: "albums"
    sort = if params["sort"] in @sorts, do: params["sort"], else: "relevance"

    render(conn, :index,
      page_title: "Buscar",
      q: q,
      genre: genre,
      tab: tab,
      sort: sort,
      genres: if(tab == "albums", do: Catalog.list_genres(), else: []),
      results: results(tab, q, genre, sort)
    )
  end

  defp results("albums", q, genre, sort),
    do: Catalog.list_albums(%{"q" => q, "genre" => genre, "sort" => sort})

  defp results("songs", q, _genre, _sort), do: Catalog.search_tracks(q)
  defp results("artists", q, _genre, _sort), do: Catalog.search_artists(q)
  defp results("users", q, _genre, _sort), do: Accounts.search_users(q)
  defp results("lists", q, _genre, _sort), do: Lists.search_lists(q)
end

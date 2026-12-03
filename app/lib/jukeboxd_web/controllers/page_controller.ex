defmodule JukeboxdWeb.PageController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Reviews}

  def home(conn, _params) do
    render(conn, :home,
      recent_reviews: Reviews.list_recent_reviews(5),
      most_rated: Catalog.most_rated(4),
      top_rated: Catalog.top_rated(6),
      newest: Catalog.newest(6)
    )
  end
end

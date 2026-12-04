defmodule JukeboxdWeb.PageController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Reviews, Social}

  def home(conn, _params) do
    user = conn.assigns.current_user

    render(conn, :home,
      activity: user && Social.feed(user, 5),
      suggestions: user && Social.suggestions(user, 3),
      recent_reviews: Reviews.list_recent_reviews(5),
      most_rated: Catalog.most_rated(4),
      top_rated: Catalog.top_rated(6),
      newest: Catalog.newest(6)
    )
  end
end

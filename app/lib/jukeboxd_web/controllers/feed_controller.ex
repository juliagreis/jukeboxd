defmodule JukeboxdWeb.FeedController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Social

  def index(conn, _params) do
    render(conn, :index,
      page_title: "Feed",
      items: Social.feed(conn.assigns.current_user, 20)
    )
  end
end

defmodule JukeboxdWeb.ListController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Lists
  alias JukeboxdWeb.UserAuth

  action_fallback JukeboxdWeb.FallbackController

  def index(conn, %{"filter" => "mine"}) do
    case conn.assigns.current_user do
      nil ->
        UserAuth.require_login(conn, [])

      user ->
        render(conn, :index,
          page_title: "Listas",
          filter: "mine",
          lists: Lists.list_lists_by_user(user.id)
        )
    end
  end

  def index(conn, _params) do
    render(conn, :index, page_title: "Listas", filter: "all", lists: Lists.list_lists())
  end

  def show(conn, %{"id" => id}) do
    with {:ok, list} <- Lists.fetch_list(id) do
      render(conn, :show, page_title: list.title, list: list)
    end
  end
end

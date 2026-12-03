defmodule JukeboxdWeb.ProfileController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Library, Lists, Reviews}

  action_fallback JukeboxdWeb.FallbackController

  @tabs ~w(diary reviews favorites lists)

  def show(conn, %{"handle" => handle} = params) do
    tab = if params["tab"] in @tabs, do: params["tab"], else: "diary"

    with {:ok, user} <- Accounts.fetch_user_by_handle(handle) do
      render(conn, :show,
        page_title: user.name,
        profile: user,
        counts: Library.counts(user.id),
        tab: tab,
        items: items(tab, user)
      )
    end
  end

  defp items("diary", user), do: Library.list_diary(user.id)
  defp items("reviews", user), do: Reviews.list_reviews_by_user(user.id)
  defp items("favorites", user), do: Library.list_favorites(user.id)
  defp items("lists", user), do: Lists.list_lists_by_user(user.id)
end

defmodule JukeboxdWeb.ProfileController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Library, Lists, Reviews, Social}

  action_fallback JukeboxdWeb.FallbackController

  @tabs ~w(diary reviews favorites lists)

  def show(conn, %{"handle" => handle} = params) do
    tab = if params["tab"] in @tabs, do: params["tab"], else: "diary"

    with {:ok, user} <- Accounts.fetch_user_by_handle(handle) do
      render(conn, :show,
        page_title: user.name,
        profile: user,
        counts: Library.counts(user.id),
        social: Social.counts(user.id),
        following: following?(conn.assigns.current_user, user),
        tab: tab,
        items: items(tab, user)
      )
    end
  end

  def followers(conn, %{"handle" => handle}) do
    with {:ok, user} <- Accounts.fetch_user_by_handle(handle) do
      render(conn, :people,
        page_title: "Seguidores de #{user.name}",
        profile: user,
        heading: "Seguidores",
        empty: "Ninguém segue #{user.name} ainda.",
        people: Social.list_followers(user.id)
      )
    end
  end

  def following(conn, %{"handle" => handle}) do
    with {:ok, user} <- Accounts.fetch_user_by_handle(handle) do
      render(conn, :people,
        page_title: "Quem #{user.name} segue",
        profile: user,
        heading: "Seguindo",
        empty: "#{user.name} ainda não segue ninguém.",
        people: Social.list_following(user.id)
      )
    end
  end

  defp following?(nil, _user), do: false
  defp following?(current, user), do: Social.following?(current.id, user.id)

  defp items("diary", user), do: Library.list_diary(user.id)
  defp items("reviews", user), do: Reviews.list_reviews_by_user(user.id)
  defp items("favorites", user), do: Library.list_favorites(user.id)
  defp items("lists", user), do: Lists.list_lists_by_user(user.id)
end

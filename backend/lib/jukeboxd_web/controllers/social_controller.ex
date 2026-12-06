defmodule JukeboxdWeb.SocialController do
  use JukeboxdWeb, :controller
  alias Jukeboxd.{Accounts, Social}
  alias JukeboxdWeb.Serializers
  action_fallback(JukeboxdWeb.FallbackController)

  def follow(conn, %{"handle" => handle}),
    do:
      with(
        {:ok, user} <- Social.follow(conn.assigns.current_user, handle),
        do: json(conn, %{data: %{following: true, user: Serializers.user(user)}})
      )

  def unfollow(conn, %{"handle" => handle}),
    do:
      with(
        :ok <- Social.unfollow(conn.assigns.current_user, handle),
        do: json(conn, %{data: %{following: false}})
      )

  def followers(conn, %{"handle" => handle}), do: users(conn, handle, &Social.followers/1)
  def following(conn, %{"handle" => handle}), do: users(conn, handle, &Social.following/1)

  defp users(conn, handle, fun) do
    case Accounts.get_user_by_handle(handle) do
      %{} = user ->
        json(conn, %{data: Enum.map(fun.(user.id), &Serializers.user/1)})

      nil ->
        {:error, :not_found}
    end
  end

  def suggestions(conn, _params) do
    users = Social.suggestions(conn.assigns[:current_user], 10)
    json(conn, %{data: Enum.map(users, &Serializers.user/1)})
  end
end

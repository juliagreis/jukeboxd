defmodule JukeboxdWeb.SocialController do
  use JukeboxdWeb, :controller
  alias Jukeboxd.{Accounts, Lists, Reviews, Social}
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
        render_users(conn, fun.(user.id))

      nil ->
        {:error, :not_found}
    end
  end

  def review_likes(conn, %{"id" => id}),
    do: with({:ok, users} <- Reviews.likers(id), do: render_users(conn, users))

  def list_likes(conn, %{"id" => id}),
    do:
      with(
        {:ok, list} <- Lists.fetch(id, conn.assigns[:current_user]),
        do: render_users(conn, Lists.likers(list))
      )

  defp render_users(conn, users), do: json(conn, people_data(conn.assigns[:current_user], users))

  @doc false
  def people_data(viewer, users) do
    followed = Social.followed_ids(viewer, Enum.map(users, & &1.id))
    %{data: Enum.map(users, &Map.put(Serializers.user(&1), :following, &1.id in followed))}
  end

  @doc false
  def compatibility_data(me, other) do
    r = Social.compatibility(me, other)
    %{data: %{r | shared: Enum.map(r.shared, &Serializers.album/1)}}
  end

  def suggestions(conn, _params) do
    users = Social.suggestions(conn.assigns[:current_user], 10)
    json(conn, %{data: Enum.map(users, &Serializers.user/1)})
  end

  @doc "GET /api/users/:handle/compatibility (login)"
  def compatibility(conn, %{"handle" => handle}) do
    me = conn.assigns.current_user

    case Accounts.get_user_by_handle(handle) do
      nil ->
        {:error, :not_found}

      %{id: id} when id == me.id ->
        {:error, :forbidden}

      other ->
        json(conn, compatibility_data(me, other))
    end
  end
end

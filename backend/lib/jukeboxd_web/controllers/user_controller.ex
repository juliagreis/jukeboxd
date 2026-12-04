defmodule JukeboxdWeb.UserController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Library, Reviews}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/users/:handle"
  def show(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      json(conn, %{data: Map.put(Serializers.user(user), :counts, Library.counts(user.id))})
    end
  end

  @doc "PATCH /api/me  {name, handle, bio, avatarUrl}"
  def update(conn, params) do
    attrs = Map.put_new(params, "avatar_url", params["avatarUrl"])

    with {:ok, user} <- Accounts.update_profile(conn.assigns.current_user, attrs) do
      json(conn, %{data: Serializers.me(user)})
    end
  end

  @doc "GET /api/users/:handle/diary"
  def diary(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      json(conn, %{data: user.id |> Library.list_diary() |> Enum.map(&Serializers.diary_entry/1)})
    end
  end

  @doc "GET /api/users/:handle/reviews"
  def reviews(conn, %{"handle" => handle} = params) do
    with {:ok, user} <- fetch_user(handle) do
      entries = Reviews.list_reviews_by_user(user.id, params)
      json(conn, %{data: Enum.map(entries, &Serializers.review/1)})
    end
  end

  @doc "GET /api/users/:handle/favorites"
  def favorites(conn, %{"handle" => handle}) do
    with {:ok, user} <- fetch_user(handle) do
      json(conn, %{data: user.id |> Library.list_favorites() |> Enum.map(&Serializers.album/1)})
    end
  end

  defp fetch_user(handle) do
    case Accounts.get_user_by_handle(handle) do
      nil -> {:error, :not_found}
      user -> {:ok, user}
    end
  end
end

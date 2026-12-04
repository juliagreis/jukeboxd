defmodule JukeboxdWeb.FollowController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Social

  action_fallback JukeboxdWeb.FallbackController

  def update(conn, %{"handle" => handle}) do
    user = conn.assigns.current_user

    case Social.follow(user, handle) do
      {:ok, target} ->
        conn
        |> put_flash(:info, "Agora você segue #{target.name}.")
        |> redirect(to: ~p"/@#{target.handle}")

      {:error, :self} ->
        self_error(conn, user)

      error ->
        error
    end
  end

  def delete(conn, %{"handle" => handle}) do
    user = conn.assigns.current_user

    case Social.unfollow(user, handle) do
      {:ok, target} ->
        conn
        |> put_flash(:info, "Você deixou de seguir #{target.name}.")
        |> redirect(to: ~p"/@#{target.handle}")

      {:error, :self} ->
        self_error(conn, user)

      error ->
        error
    end
  end

  defp self_error(conn, user) do
    conn
    |> put_flash(:error, "Você não pode seguir a si mesmo.")
    |> redirect(to: ~p"/@#{user.handle}")
  end
end

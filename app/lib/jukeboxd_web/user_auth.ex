defmodule JukeboxdWeb.UserAuth do
  @moduledoc "Sessão de login: plugs do roteador e funções usadas pelos controllers."

  use JukeboxdWeb, :verified_routes

  import Plug.Conn
  import Phoenix.Controller

  alias Jukeboxd.Accounts

  def fetch_current_user(conn, _opts) do
    assign(conn, :current_user, Accounts.get_user(get_session(conn, :user_id)))
  end

  def require_login(conn, _opts) do
    if conn.assigns.current_user do
      conn
    else
      conn
      |> save_return_to()
      |> put_flash(:error, "Entre na sua conta para continuar.")
      |> redirect(to: ~p"/login")
      |> halt()
    end
  end

  def redirect_if_logged_in(conn, _opts) do
    if conn.assigns.current_user,
      do: conn |> redirect(to: ~p"/") |> halt(),
      else: conn
  end

  def log_in_user(conn, user) do
    return_to = get_session(conn, :return_to) || ~p"/"
    Plug.CSRFProtection.delete_csrf_token()

    # sessão nova no login, para ninguém reaproveitar uma sessão antiga
    conn
    |> configure_session(renew: true)
    |> clear_session()
    |> put_session(:user_id, user.id)
    |> redirect(to: return_to)
  end

  def log_out_user(conn) do
    conn |> configure_session(drop: true) |> redirect(to: ~p"/")
  end

  # só GET: repetir um POST depois do login não faz sentido
  defp save_return_to(%{method: "GET"} = conn) do
    put_session(conn, :return_to, current_path(conn))
  end

  defp save_return_to(conn), do: conn
end

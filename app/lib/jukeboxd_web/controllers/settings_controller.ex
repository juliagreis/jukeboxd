defmodule JukeboxdWeb.SettingsController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Accounts

  def edit(conn, _params) do
    render_form(conn, Accounts.change_profile(conn.assigns.current_user))
  end

  def update(conn, %{"user" => params}) when is_map(params) do
    case Accounts.update_profile(conn.assigns.current_user, params) do
      {:ok, user} ->
        conn
        |> put_flash(:info, "Perfil atualizado.")
        |> redirect(to: ~p"/@#{user.handle}")

      {:error, changeset} ->
        conn |> put_status(:unprocessable_entity) |> render_form(changeset)
    end
  end

  defp render_form(conn, changeset) do
    render(conn, :edit, page_title: "Editar perfil", form: Phoenix.Component.to_form(changeset))
  end
end

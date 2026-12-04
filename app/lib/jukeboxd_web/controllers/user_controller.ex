defmodule JukeboxdWeb.UserController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Accounts
  alias JukeboxdWeb.UserAuth

  def new(conn, _params), do: render_form(conn, Accounts.change_registration())

  def create(conn, %{"user" => params}) when is_map(params) do
    case Accounts.register_user(params) do
      {:ok, user} ->
        UserAuth.log_in_user(conn, user)

      {:error, changeset} ->
        conn |> put_status(:unprocessable_entity) |> render_form(changeset)
    end
  end

  defp render_form(conn, changeset) do
    render(conn, :new, page_title: "Criar conta", form: Phoenix.Component.to_form(changeset))
  end
end

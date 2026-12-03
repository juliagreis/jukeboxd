defmodule JukeboxdWeb.SessionController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Accounts
  alias JukeboxdWeb.UserAuth

  def new(conn, _params), do: render_form(conn, %{}, nil)

  def create(conn, %{"user" => params}) when is_map(params) do
    case Accounts.authenticate(params["email"], params["password"]) do
      {:ok, user} ->
        UserAuth.log_in_user(conn, user)

      {:error, :invalid_credentials} ->
        email = if is_binary(params["email"]), do: params["email"], else: ""

        conn
        |> put_status(:unprocessable_entity)
        |> render_form(%{"email" => email}, "E-mail ou senha inválidos.")
    end
  end

  def delete(conn, _params), do: UserAuth.log_out_user(conn)

  defp render_form(conn, params, error) do
    form = Phoenix.Component.to_form(params, as: :user)
    render(conn, :new, page_title: "Entrar", form: form, error: error)
  end
end

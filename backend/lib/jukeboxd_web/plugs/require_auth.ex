defmodule JukeboxdWeb.Plugs.RequireAuth do
  @moduledoc "Responde 401 quando não há usuário autenticado. Usar depois de FetchCurrentUser."

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  def init(opts), do: opts

  def call(%{assigns: %{current_user: %Jukeboxd.Accounts.User{}}} = conn, _opts), do: conn

  def call(conn, _opts) do
    conn
    |> put_status(:unauthorized)
    |> json(%{error: "Faça login para continuar."})
    |> halt()
  end
end

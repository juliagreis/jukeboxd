defmodule JukeboxdWeb.Plugs.FetchCurrentUser do
  @moduledoc """
  Lê `user_id` da sessão cookie e coloca o usuário em
  `conn.assigns.current_user` (ou `nil` para visitantes). Nunca bloqueia a requisição.
  """

  import Plug.Conn

  alias Jukeboxd.Accounts

  def init(opts), do: opts

  def call(conn, _opts) do
    with user_id when is_binary(user_id) <- get_session(conn, :user_id),
         %Jukeboxd.Accounts.User{} = user <- Accounts.get_user(user_id) do
      assign(conn, :current_user, user)
    else
      _ -> assign(conn, :current_user, nil)
    end
  end
end

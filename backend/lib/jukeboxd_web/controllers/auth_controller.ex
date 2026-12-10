defmodule JukeboxdWeb.AuthController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Accounts, Social, Spotify}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "POST /api/auth/register  {name, handle, email, password}"
  def register(conn, params) do
    with {:ok, user} <- Accounts.register_user(params) do
      conn
      |> configure_session(renew: true)
      |> put_session(:user_id, user.id)
      |> put_status(:created)
      |> json(%{user: Serializers.me(user)})
    end
  end

  @doc "POST /api/auth/login  {email, password}"
  def login(conn, %{"email" => email, "password" => password}) do
    with {:ok, user} <- Accounts.authenticate(email, password) do
      conn
      |> configure_session(renew: true)
      |> put_session(:user_id, user.id)
      |> json(%{user: Serializers.me(user)})
    end
  end

  def login(_conn, _params), do: {:error, :invalid_credentials}

  @doc "GET /api/auth/me"
  def me(%{assigns: %{current_user: nil}} = conn, _params), do: json(conn, %{user: nil})

  # além do usuário: contagem do sino e status do Spotify, para as páginas não pedirem à parte
  def me(conn, _params) do
    user = conn.assigns.current_user
    available = Spotify.available?()
    connection = if available, do: Spotify.get_connection(user.id)

    json(conn, %{
      user: Serializers.me(user),
      unreadNotifications: Social.unread_count(user.id),
      spotify: %{
        available: available,
        connected: connection != nil,
        displayName: connection && connection.display_name
      }
    })
  end

  def logout(conn, _params),
    do: conn |> configure_session(drop: true) |> send_resp(:no_content, "")

  def csrf(conn, _params), do: json(conn, %{csrfToken: get_csrf_token()})
end

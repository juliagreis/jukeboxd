defmodule JukeboxdWeb.Plugs.AuthRateLimit do
  @moduledoc "Limita cadastro e login por IP e identificador de e-mail."
  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias Jukeboxd.RateLimit

  def init(opts), do: opts

  def call(%{request_path: path, method: "POST"} = conn, _opts)
      when path in ["/api/auth/login", "/api/auth/register"] do
    ip = conn.remote_ip |> :inet.ntoa() |> to_string()

    email =
      case conn.params["email"] do
        e when is_binary(e) -> String.downcase(e)
        _ -> "anonymous"
      end

    cfg = Application.get_env(:jukeboxd, :auth_rate_limit, [])
    scale_ms = Keyword.get(cfg, :scale_ms, 60_000)
    ip_limit = Keyword.get(cfg, :ip_limit, 10)
    email_limit = Keyword.get(cfg, :email_limit, 5)

    with {:allow, _} <- RateLimit.hit("auth:ip:" <> ip, scale_ms, ip_limit),
         {:allow, _} <- RateLimit.hit("auth:email:" <> email, scale_ms, email_limit) do
      conn
    else
      _ ->
        conn
        |> put_status(:too_many_requests)
        |> json(%{error: "Muitas tentativas. Tente novamente em breve."})
        |> halt()
    end
  end

  def call(conn, _opts), do: conn
end

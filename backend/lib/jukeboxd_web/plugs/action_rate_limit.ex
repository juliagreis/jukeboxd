defmodule JukeboxdWeb.Plugs.ActionRateLimit do
  @moduledoc """
  Limita publicação de resenhas, comentários e buscas.

  * resenhas e comentários: por usuário logado (ou IP);
  * busca: por IP.

  Os limites vêm de `config :jukeboxd, :action_rate_limit`.
  """
  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias Jukeboxd.RateLimit

  @review_path ~r{^/api/(albums|tracks)/[^/]+/reviews$}
  @comment_path ~r{^/api/reviews/[^/]+/comments$}

  def init(opts), do: opts

  def call(%{method: "POST", request_path: path} = conn, _opts) do
    if Regex.match?(@review_path, path) or Regex.match?(@comment_path, path) do
      check(conn, "write", subject(conn), :write_limit, 20)
    else
      conn
    end
  end

  def call(%{method: "GET", request_path: "/api/search"} = conn, _opts),
    do: check(conn, "search", ip(conn), :search_limit, 60)

  def call(conn, _opts), do: conn

  defp check(conn, bucket, who, key, default) do
    cfg = Application.get_env(:jukeboxd, :action_rate_limit, [])
    scale_ms = Keyword.get(cfg, :scale_ms, 60_000)
    limit = Keyword.get(cfg, key, default)

    case RateLimit.hit("action:#{bucket}:#{who}", scale_ms, limit) do
      {:allow, _count} ->
        conn

      _ ->
        conn
        |> put_resp_header("retry-after", Integer.to_string(div(scale_ms, 1000)))
        |> put_status(:too_many_requests)
        |> json(%{error: "Muitas tentativas. Tente novamente em breve."})
        |> halt()
    end
  end

  defp subject(%{assigns: %{current_user: %{id: id}}}), do: "user:" <> id
  defp subject(conn), do: "ip:" <> ip(conn)

  defp ip(conn), do: conn.remote_ip |> :inet.ntoa() |> to_string()
end

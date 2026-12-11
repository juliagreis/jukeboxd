defmodule JukeboxdWeb.HealthController do
  use JukeboxdWeb, :controller

  alias Ecto.Adapters.SQL

  @doc "GET /api/health: confirma que a API está de pé e que o banco responde."
  def index(conn, _params) do
    database =
      case SQL.query(Jukeboxd.Repo, "SELECT 1", []) do
        {:ok, _result} -> "up"
        _ -> "down"
      end

    json(conn, %{status: "ok", database: database})
  end
end

defmodule Jukeboxd.Repo do
  use Ecto.Repo,
    otp_app: :jukeboxd,
    adapter: Ecto.Adapters.Postgres
end

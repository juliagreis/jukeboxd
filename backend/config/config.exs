# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :jukeboxd,
  ecto_repos: [Jukeboxd.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :jukeboxd, JukeboxdWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: JukeboxdWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Jukeboxd.PubSub,
  live_view: [signing_salt: "j2CycL5x"]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

config :hammer,
  backend: {Hammer.Backend.ETS, [expiry_ms: 3_600_000, cleanup_interval_ms: 60_000]}

config :jukeboxd,
  music_brainz_client: Jukeboxd.MusicBrainz.Client,
  spotify_client: Jukeboxd.Spotify.Client,
  music_brainz_user_agent: "Jukeboxd/0.1 (contact@example.com)"

config :jukeboxd,
  action_rate_limit: [write_limit: 20, search_limit: 60, scale_ms: 60_000]

config :jukeboxd, Oban,
  repo: Jukeboxd.Repo,
  queues: [default: 10, catalog: 1, exports: 2],
  plugins: [
    {Oban.Plugins.Cron,
     crontab: [
       {"0 3 * * *", Jukeboxd.Workers.RefreshCatalogWorker}
     ]}
  ]

# o `code` de autorização do Spotify não vai para os logs
config :phoenix, :filter_parameters, ["password", "code", "state"]

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"

import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :jukeboxd, Jukeboxd.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "jukeboxd_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :jukeboxd, JukeboxdWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "3l2lc0y3r0Mtv78LCY81Anl3OQFHpVDu8o3I+UBxREM6QfpYkMF94t/lD1okcZ5u",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

config :jukeboxd,
  music_brainz_client: Jukeboxd.MusicBrainzMock,
  spotify_client: Jukeboxd.SpotifyMock,
  deezer_client: Jukeboxd.DeezerMock,
  public_cache_ttl: 0,
  auth_rate_limit: [ip_limit: 1_000, email_limit: 1_000, scale_ms: 60_000],
  action_rate_limit: [write_limit: 1_000, search_limit: 1_000, scale_ms: 60_000]

config :jukeboxd, Oban, testing: :manual

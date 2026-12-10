import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/jukeboxd start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :jukeboxd, JukeboxdWeb.Endpoint, server: true
end

config :jukeboxd, JukeboxdWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# Spotify: sem as duas variáveis o app funciona normal e o botão de conectar some.
config :jukeboxd, :spotify,
  client_id: System.get_env("SPOTIFY_CLIENT_ID"),
  client_secret: System.get_env("SPOTIFY_CLIENT_SECRET")

musicbrainz_contact = System.get_env("MUSICBRAINZ_CONTACT")
musicbrainz_user_agent = System.get_env("MUSICBRAINZ_USER_AGENT")

cond do
  is_binary(musicbrainz_user_agent) and musicbrainz_user_agent != "" ->
    config(:jukeboxd, :music_brainz_user_agent, musicbrainz_user_agent)

  is_binary(musicbrainz_contact) and musicbrainz_contact != "" ->
    config(:jukeboxd, :music_brainz_user_agent, "Jukeboxd/0.1 (#{musicbrainz_contact})")

  config_env() == :prod ->
    raise "Set MUSICBRAINZ_CONTACT or MUSICBRAINZ_USER_AGENT before running Jukeboxd in production."

  true ->
    config(:jukeboxd, :music_brainz_user_agent, "Jukeboxd/0.1 (local development)")
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  # DATABASE_NAME troca o banco da URL (permite usar um banco próprio num servidor compartilhado).
  database_url =
    case System.get_env("DATABASE_NAME") do
      name when name in [nil, ""] -> database_url
      name -> database_url |> URI.parse() |> Map.put(:path, "/" <> name) |> URI.to_string()
    end

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :jukeboxd, Jukeboxd.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # a instância grátis do Render é lenta: a requisição espera uma conexão livre em vez de virar erro 500
    queue_target: 5_000,
    queue_interval: 10_000,
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  # O Phoenix exige 64 bytes; o valor gerado pelo Render (generateValue) tem 44.
  secret_key_base =
    if byte_size(secret_key_base) < 64,
      do: Base.encode64(:crypto.hash(:sha512, secret_key_base)),
      else: secret_key_base

  host = System.get_env("PHX_HOST") || System.get_env("RENDER_EXTERNAL_HOSTNAME") || "example.com"

  config :jukeboxd, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :jukeboxd, JukeboxdWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :jukeboxd, JukeboxdWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :jukeboxd, JukeboxdWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end

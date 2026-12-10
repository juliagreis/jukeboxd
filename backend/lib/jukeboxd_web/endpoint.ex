defmodule JukeboxdWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :jukeboxd

  # The session will be stored in the cookie and signed,
  # this means its contents can be read but not tampered with.
  # Set :encryption_salt if you would also like to encrypt it.
  @session_options [
    store: :cookie,
    key: "_jukeboxd_key",
    signing_salt: "6IidPxYp",
    same_site: "Lax",
    http_only: true,
    secure: Application.compile_env(:jukeboxd, :session_secure, false)
  ]

  # Estáticos servidos de "priv/static". Com `gzip: true` o Plug.Static entrega o arquivo `.gz` ao lado
  # do original quando o navegador aceita (`sh scripts/sync-static.sh` gera os `.gz`).
  # css/js/imagens: cache de 10 min (sem versão no nome, um cache longo deixaria JS velho depois do deploy); as páginas HTML sempre revalidam, para um deploy aparecer logo.
  plug(Plug.Static,
    at: "/",
    from: :jukeboxd,
    gzip: true,
    cache_control_for_etags: "public, max-age=600",
    only: ~w(favicon.ico robots.txt),
    only_matching: ~w(css js images fonts)
  )

  plug(Plug.Static,
    at: "/",
    from: :jukeboxd,
    gzip: true,
    cache_control_for_etags: "public, max-age=0, must-revalidate",
    only:
      ~w(index.html login.html register.html album.html artist.html track.html lists.html list-detail.html profile.html search.html stats.html)
  )

  # Code reloading can be explicitly enabled under the
  # :code_reloader configuration of your endpoint.
  if code_reloading? do
    plug(Phoenix.CodeReloader)
    plug(Phoenix.Ecto.CheckRepoStatus, otp_app: :jukeboxd)
  end

  plug(Plug.RequestId)
  plug(Plug.Telemetry, event_prefix: [:phoenix, :endpoint])

  plug(Plug.Parsers,
    parsers: [:urlencoded, {:multipart, length: 2_500_000}, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()
  )

  plug(Plug.MethodOverride)
  plug(Plug.Head)
  plug(Plug.Session, @session_options)
  plug(JukeboxdWeb.Router)
end

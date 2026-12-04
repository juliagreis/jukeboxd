defmodule Jukeboxd.MusicBrainz.Client do
  @behaviour Jukeboxd.MusicBrainz
  @base_url "https://musicbrainz.org/ws/2"
  @rate_limit_key "musicbrainz:api"
  @max_throttle_attempts 10

  @impl true
  def search_release_groups(query, opts \\ []) do
    get("/release-group",
      query: [query: query, fmt: "json", limit: Keyword.get(opts, :limit, 20)]
    )
  end

  @impl true
  def search_artists(query, opts \\ []) do
    get("/artist",
      query: [query: query, fmt: "json", limit: Keyword.get(opts, :limit, 20)]
    )
  end

  @impl true
  def search_recordings(query, opts \\ []) do
    get("/recording",
      query: [query: query, fmt: "json", limit: Keyword.get(opts, :limit, 20)]
    )
  end

  @impl true
  def release_group(mbid),
    do: get("/release-group/#{mbid}", query: [inc: "artist-credits+genres+releases", fmt: "json"])

  @impl true
  def release_tracks(mbid), do: get("/release/#{mbid}", query: [inc: "recordings", fmt: "json"])

  defp get(path, options) do
    with :ok <- throttle(@max_throttle_attempts) do
      user_agent =
        Application.get_env(
          :jukeboxd,
          :music_brainz_user_agent,
          "Jukeboxd/0.1 (contact@example.com)"
        )

      case Req.get(
             @base_url <> path,
             Keyword.merge(options, headers: [{"user-agent", user_agent}], receive_timeout: 10_000)
           ) do
        {:ok, %{status: status, body: body}} when status in 200..299 -> {:ok, body}
        {:ok, %{status: status}} -> {:error, {:http, status}}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  # Respeita o limite de ~1 req/s da API do MusicBrainz usando Hammer.
  defp throttle(0), do: {:error, :rate_limited}

  defp throttle(attempts) do
    case Jukeboxd.RateLimit.hit(@rate_limit_key, 1_000, 1) do
      {:allow, _count} ->
        :ok

      {:deny, retry_after_ms} ->
        Process.sleep(min(max(retry_after_ms, 50), 1_000))
        throttle(attempts - 1)
    end
  end
end

defmodule Jukeboxd.MusicBrainz.Client do
  @moduledoc false
  @behaviour Jukeboxd.MusicBrainz
  @base_url "https://musicbrainz.org/ws/2"
  @rate_limit_key "musicbrainz:api"
  @max_throttle_attempts 10
  @max_request_retries 3

  @impl true
  def search_release_groups(query, opts \\ []) do
    get("/release-group",
      params: [
        query: query,
        fmt: "json",
        limit: min(Keyword.get(opts, :limit, 20), 100),
        offset: Keyword.get(opts, :offset, 0)
      ]
    )
  end

  @impl true
  def search_artists(query, opts \\ []) do
    get("/artist",
      params: [query: query, fmt: "json", limit: Keyword.get(opts, :limit, 20)]
    )
  end

  @impl true
  def search_recordings(query, opts \\ []) do
    get("/recording",
      params: [query: query, fmt: "json", limit: Keyword.get(opts, :limit, 20)]
    )
  end

  @impl true
  def release_group(mbid),
    do:
      get("/release-group/#{mbid}", params: [inc: "artist-credits+genres+releases", fmt: "json"])

  @impl true
  def release_tracks(mbid), do: get("/release/#{mbid}", params: [inc: "recordings", fmt: "json"])

  @impl true
  def cover_exists?(mbid) do
    user_agent =
      Application.get_env(:jukeboxd, :music_brainz_user_agent, "Jukeboxd/0.1 (local development)")

    case Req.head("https://coverartarchive.org/release-group/#{mbid}/front-500",
           headers: [{"user-agent", user_agent}],
           receive_timeout: 3_000,
           retry: false
         ) do
      {:ok, %{status: status}} when status in 200..299 -> {:ok, true}
      {:ok, %{status: 404}} -> {:ok, false}
      {:ok, %{status: status}} -> {:error, {:http, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp get(path, options) do
    request(path, options, @max_request_retries)
  end

  defp request(path, options, retries_left) do
    with :ok <- throttle(@max_throttle_attempts) do
      user_agent =
        Application.get_env(
          :jukeboxd,
          :music_brainz_user_agent,
          "Jukeboxd/0.1 (local development)"
        )

      case Req.get(
             @base_url <> path,
             Keyword.merge(options,
               headers: [{"user-agent", user_agent}],
               receive_timeout: 10_000
             )
           ) do
        {:ok, %{status: status, body: body}} when status in 200..299 ->
          {:ok, body}

        {:ok, %{status: status}} when status == 429 or status in 500..599 ->
          retry(path, options, retries_left, {:http, status})

        {:ok, %{status: status}} ->
          {:error, {:http, status}}

        {:error, reason} ->
          retry(path, options, retries_left, reason)
      end
    end
  end

  defp retry(_path, _options, 0, reason), do: {:error, reason}

  defp retry(path, options, retries_left, _reason) do
    retry_number = @max_request_retries - retries_left + 1
    Process.sleep(round(:math.pow(2, retry_number - 1) * 1_000))
    request(path, options, retries_left - 1)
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

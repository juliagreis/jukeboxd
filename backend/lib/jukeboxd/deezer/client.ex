defmodule Jukeboxd.Deezer.Client do
  @moduledoc false
  @behaviour Jukeboxd.Deezer

  @impl true
  def search_albums(title, artist) do
    # a busca avançada (artist:"" album:"") deixa de achar discos que a simples acha
    query = "#{artist} #{title}"

    case Req.get("https://api.deezer.com/search/album",
           params: [q: query, limit: 5],
           receive_timeout: 4_000,
           retry: false
         ) do
      {:ok, %{status: 200, body: %{"data" => albums}}} when is_list(albums) -> {:ok, albums}
      {:ok, %{status: 200, body: %{"error" => error}}} -> {:error, error}
      {:ok, %{status: status}} -> {:error, {:http, status}}
      {:error, reason} -> {:error, reason}
    end
  end
end

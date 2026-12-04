defmodule JukeboxdWeb.SearchController do
  use JukeboxdWeb, :controller
  alias Jukeboxd.Catalog
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  def index(conn, params) do
    result = Catalog.search(params)
    type = params["type"]

    data = %{}

    data =
      if type in [nil, "", "albums"],
        do: Map.put(data, :albums, Enum.map(result.albums, &Serializers.album/1)),
        else: data

    data =
      if type in [nil, "", "artists"],
        do: Map.put(data, :artists, Enum.map(result.artists, &Serializers.artist/1)),
        else: data

    json(conn, %{data: data, nextCursor: nil})
  end

  def sync(conn, %{"mbid" => mbid}) do
    with {:ok, album} <- Catalog.sync_release_group(mbid) do
      conn |> put_status(:created) |> json(%{data: Serializers.album(album)})
    end
  end
end

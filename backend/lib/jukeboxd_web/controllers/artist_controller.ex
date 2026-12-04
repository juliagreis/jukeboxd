defmodule JukeboxdWeb.ArtistController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Catalog
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/artists?q="
  def index(conn, params) do
    json(conn, %{data: params |> Catalog.list_artists() |> Enum.map(&Serializers.artist/1)})
  end

  @doc "GET /api/artists/:id — artista + discografia"
  def show(conn, %{"id" => id}) do
    with {:ok, artist} <- Catalog.fetch_artist(id) do
      albums = artist.id |> Catalog.list_artist_albums() |> Enum.map(&Serializers.album/1)
      json(conn, %{data: Map.put(Serializers.artist(artist), :albums, albums)})
    end
  end
end

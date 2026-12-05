defmodule JukeboxdWeb.RecommendationController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Catalog
  alias JukeboxdWeb.Serializers

  def index(conn, _params) do
    albums = Catalog.recommendations(conn.assigns.current_user.id)

    json(conn, %{
      data:
        Enum.map(albums, fn {album, reason} ->
          Serializers.album(album, %{recommendationReason: reason})
        end)
    })
  end
end

defmodule JukeboxdWeb.TrackController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Library}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  def show(conn, %{"id" => id}) do
    with {:ok, track} <- Catalog.fetch_track(id) do
      extras =
        case conn.assigns.current_user do
          nil ->
            %{}

          user ->
            %{
              favorited: Library.track_favorited?(user.id, track.id),
              userRating: Jukeboxd.Reviews.get_user_track_rating_value(user.id, track.id)
            }
        end

      json(conn, %{data: Serializers.track_detail(track, extras)})
    end
  end
end

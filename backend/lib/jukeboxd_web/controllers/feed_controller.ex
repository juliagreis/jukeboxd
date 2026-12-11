defmodule JukeboxdWeb.FeedController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Social
  alias JukeboxdWeb.Serializers

  def index(conn, _params) do
    items = conn.assigns.current_user |> viewer_id() |> Social.feed_items()
    json(conn, %{data: Enum.map(items, &Serializers.feed_item/1), nextCursor: nil})
  end

  defp viewer_id(nil), do: nil
  defp viewer_id(user), do: user.id
end

defmodule JukeboxdWeb.FeedController do
  use JukeboxdWeb, :controller
  alias Jukeboxd.Social

  def index(conn, _params) do
    data =
      Enum.map(Social.feed(conn.assigns.current_user.id), fn a ->
        %{
          id: a.id,
          actor: JukeboxdWeb.Serializers.user(a.actor),
          verb: a.verb,
          targetType: a.target_type,
          targetId: a.target_id,
          metadata: a.metadata,
          insertedAt: a.inserted_at
        }
      end)

    json(conn, %{data: data, nextCursor: nil})
  end
end

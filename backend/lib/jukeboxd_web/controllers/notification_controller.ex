defmodule JukeboxdWeb.NotificationController do
  use JukeboxdWeb, :controller
  alias Jukeboxd.Social
  alias JukeboxdWeb.Serializers

  @doc "GET /api/notifications"
  def index(conn, _params) do
    {items, unread} = Social.list_notifications(conn.assigns.current_user.id)

    data =
      Enum.map(items, fn %{
                           notification: n,
                           actor: actor,
                           review: review,
                           list: list,
                           album: album
                         } ->
        %{
          id: n.id,
          type: n.type,
          read: n.read_at != nil,
          insertedAt: n.inserted_at,
          actor: Serializers.user(actor),
          review:
            review.id &&
              %{id: review.id, albumId: review.album_id, albumTitle: review.album_title},
          list: list.id && %{id: list.id, title: list.title},
          album: album.id && %{id: album.id, title: album.title}
        }
      end)

    json(conn, %{data: data, unreadCount: unread})
  end

  @doc "POST /api/notifications/read"
  def read(conn, _params) do
    :ok = Social.mark_all_read(conn.assigns.current_user.id)
    json(conn, %{data: %{unreadCount: 0}})
  end
end

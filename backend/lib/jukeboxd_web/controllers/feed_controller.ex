defmodule JukeboxdWeb.FeedController do
  use JukeboxdWeb, :controller
  alias Jukeboxd.Social

  def index(conn, _params),
    do: json(conn, %{data: items(conn.assigns.current_user), nextCursor: nil})

  @doc "Atividades já serializadas (também usadas por GET /api/home)."
  def items(user) do
    Enum.map(Social.feed_items(viewer_id(user)), fn %{activity: a} = item ->
      %{
        id: a.id,
        actor: JukeboxdWeb.Serializers.user(a.actor),
        verb: a.verb,
        targetType: a.target_type,
        targetId: a.target_id,
        metadata: item.metadata,
        insertedAt: a.inserted_at
      }
      |> put_review(item.review)
    end)
  end

  defp viewer_id(nil), do: nil
  defp viewer_id(user), do: user.id

  defp put_review(map, nil), do: map

  defp put_review(map, r),
    do:
      Map.put(map, :review, %{
        id: map.targetId,
        likesCount: r.likes_count,
        commentsCount: r.comments_count,
        liked: r.liked
      })
end

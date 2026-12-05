defmodule JukeboxdWeb.ReviewController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Reviews}
  alias JukeboxdWeb.Serializers

  action_fallback(JukeboxdWeb.FallbackController)

  @doc "GET /api/albums/:id/reviews"
  def index(conn, %{"id" => album_id} = params) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      entries = Reviews.list_reviews(album.id, params, viewer_id(conn))
      json(conn, %{data: Enum.map(entries, &Serializers.review/1)})
    end
  end

  @doc "POST /api/albums/:id/reviews  {body}"
  def create(conn, %{"id" => album_id} = params) do
    with {:ok, entry} <- Reviews.create_review(conn.assigns.current_user, album_id, params) do
      conn |> put_status(:created) |> json(%{data: Serializers.review(entry)})
    end
  end

  def index_track(conn, %{"id" => track_id} = params) do
    with {:ok, track} <- Catalog.fetch_track(track_id) do
      entries = Reviews.list_track_reviews(track.id, params, viewer_id(conn))
      json(conn, %{data: Enum.map(entries, &Serializers.track_review/1)})
    end
  end

  def create_track(conn, %{"id" => track_id} = params) do
    with {:ok, entry} <- Reviews.create_track_review(conn.assigns.current_user, track_id, params) do
      conn |> put_status(:created) |> json(%{data: Serializers.track_review(entry)})
    end
  end

  @doc "PATCH /api/reviews/:id  {body}"
  def update(conn, %{"id" => id} = params) do
    with {:ok, entry} <- Reviews.update_review(conn.assigns.current_user, id, params) do
      serializer =
        if entry.review.track_id, do: &Serializers.track_review/1, else: &Serializers.review/1

      json(conn, %{data: serializer.(entry)})
    end
  end

  @doc "DELETE /api/reviews/:id"
  def delete(conn, %{"id" => id}) do
    with :ok <- Reviews.delete_review(conn.assigns.current_user, id) do
      send_resp(conn, :no_content, "")
    end
  end

  @doc "PUT /api/reviews/:id/like"
  def like(conn, %{"id" => id}) do
    with {:ok, data} <- Reviews.like_review(conn.assigns.current_user, id) do
      json(conn, %{data: data})
    end
  end

  @doc "DELETE /api/reviews/:id/like"
  def unlike(conn, %{"id" => id}) do
    with {:ok, data} <- Reviews.unlike_review(conn.assigns.current_user, id) do
      json(conn, %{data: data})
    end
  end

  @doc "GET /api/reviews/:id/comments"
  def comments(conn, %{"id" => id} = params) do
    with {:ok, comments} <- Reviews.list_comments(id, params) do
      json(conn, %{data: Enum.map(comments, &Serializers.comment/1)})
    end
  end

  @doc "POST /api/reviews/:id/comments  {body}"
  def create_comment(conn, %{"id" => id} = params) do
    with {:ok, comment} <- Reviews.add_comment(conn.assigns.current_user, id, params) do
      conn |> put_status(:created) |> json(%{data: Serializers.comment(comment)})
    end
  end

  defp viewer_id(conn), do: conn.assigns.current_user && conn.assigns.current_user.id
end

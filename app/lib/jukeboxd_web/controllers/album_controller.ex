defmodule JukeboxdWeb.AlbumController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Library, Lists, Reviews}

  action_fallback JukeboxdWeb.FallbackController

  def show(conn, %{"id" => id}) do
    user = conn.assigns.current_user

    with {:ok, album} <- Catalog.fetch_album(id) do
      render(conn, :show,
        page_title: album.title,
        album: album,
        tracks: Catalog.list_tracks(album.id),
        related: Catalog.related_albums(album),
        reviews: Reviews.list_reviews(album.id),
        # o que é do usuário logado; o visitante não tem nada disso
        my_rating: user && Reviews.get_user_rating_value(user.id, album.id),
        my_review: user && Reviews.get_user_review(user.id, album.id),
        favorite?: user != nil and Library.favorited?(user.id, album.id),
        my_lists: if(user, do: Lists.list_lists_by_user(user.id), else: []),
        list_form: Phoenix.Component.to_form(%{"list_id" => ""}),
        today: Library.today()
      )
    end
  end
end

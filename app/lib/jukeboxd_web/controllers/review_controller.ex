defmodule JukeboxdWeb.ReviewController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Reviews}
  alias Jukeboxd.Reviews.Review

  action_fallback JukeboxdWeb.FallbackController

  def new(conn, %{"album_id" => album_id}) do
    user = conn.assigns.current_user

    with {:ok, album} <- Catalog.fetch_album(album_id) do
      # uma resenha por álbum: quem já tem vai direto para a edição
      case Reviews.get_user_review(user.id, album.id) do
        nil -> render_form(conn, :new, album, Reviews.change_review(%Review{}))
        review -> redirect(conn, to: ~p"/reviews/#{review.id}/edit")
      end
    end
  end

  def create(conn, %{"album_id" => album_id, "review" => params}) when is_map(params) do
    with {:ok, album} <- Catalog.fetch_album(album_id) do
      case Reviews.create_review(conn.assigns.current_user, album.id, params) do
        {:ok, _item} ->
          conn |> put_flash(:info, "Resenha publicada.") |> redirect(to: ~p"/albums/#{album.id}")

        {:error, %Ecto.Changeset{} = changeset} ->
          conn |> put_status(:unprocessable_entity) |> render_form(:new, album, changeset)

        error ->
          error
      end
    end
  end

  def edit(conn, %{"id" => id}) do
    with {:ok, review} <- Reviews.fetch_owned_review(conn.assigns.current_user, id),
         {:ok, album} <- Catalog.fetch_album(review.album_id) do
      render_form(conn, :edit, album, Reviews.change_review(review), review)
    end
  end

  def update(conn, %{"id" => id, "review" => params}) when is_map(params) do
    user = conn.assigns.current_user

    with {:ok, review} <- Reviews.fetch_owned_review(user, id),
         {:ok, album} <- Catalog.fetch_album(review.album_id) do
      case Reviews.update_review(user, id, params) do
        {:ok, _item} ->
          conn |> put_flash(:info, "Resenha atualizada.") |> redirect(to: ~p"/albums/#{album.id}")

        {:error, %Ecto.Changeset{} = changeset} ->
          conn
          |> put_status(:unprocessable_entity)
          |> render_form(:edit, album, changeset, review)

        error ->
          error
      end
    end
  end

  def delete(conn, %{"id" => id}) do
    with {:ok, review} <- Reviews.delete_review(conn.assigns.current_user, id) do
      conn
      |> put_flash(:info, "Resenha apagada. Sua nota continua valendo.")
      |> redirect(to: ~p"/albums/#{review.album_id}")
    end
  end

  defp render_form(conn, template, album, changeset, review \\ nil) do
    render(conn, template,
      page_title: if(review, do: "Editar resenha", else: "Escrever resenha"),
      album: album,
      review: review,
      form: Phoenix.Component.to_form(changeset, as: :review)
    )
  end
end

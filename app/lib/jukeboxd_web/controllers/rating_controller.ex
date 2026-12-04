defmodule JukeboxdWeb.RatingController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Reviews

  action_fallback JukeboxdWeb.FallbackController

  def update(conn, %{"album_id" => album_id} = params) do
    case Reviews.rate_album(conn.assigns.current_user, album_id, params["rating"]) do
      {:ok, _rating} ->
        conn |> put_flash(:info, "Nota salva.") |> redirect(to: ~p"/albums/#{album_id}")

      {:error, %Ecto.Changeset{}} ->
        conn
        |> put_flash(:error, "Escolha uma nota de 0,5 a 5, de meio em meio.")
        |> redirect(to: ~p"/albums/#{album_id}")

      error ->
        error
    end
  end

  def delete(conn, %{"album_id" => album_id}) do
    case Reviews.delete_rating(conn.assigns.current_user, album_id) do
      {:ok, _album} ->
        conn |> put_flash(:info, "Nota removida.") |> redirect(to: ~p"/albums/#{album_id}")

      {:error, :has_review} ->
        conn
        |> put_flash(:error, "Apague sua resenha antes de remover a nota.")
        |> redirect(to: ~p"/albums/#{album_id}")

      error ->
        error
    end
  end
end

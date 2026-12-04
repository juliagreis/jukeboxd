defmodule JukeboxdWeb.ListItemController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Lists

  action_fallback JukeboxdWeb.FallbackController

  def create(conn, %{"album_id" => album_id, "list_id" => list_id})
      when is_binary(list_id) and list_id != "" do
    with {:ok, list} <- Lists.add_album(conn.assigns.current_user, list_id, album_id) do
      conn
      |> put_flash(:info, "Álbum na lista \"#{list.title}\".")
      |> redirect(to: ~p"/albums/#{album_id}")
    end
  end

  # sem lista escolhida (ou valor estranho no lugar do id)
  def create(conn, %{"album_id" => album_id}) do
    conn
    |> put_flash(:error, "Escolha uma lista.")
    |> redirect(to: ~p"/albums/#{album_id}")
  end

  def delete(conn, %{"list_id" => list_id, "album_id" => album_id}) do
    with {:ok, list} <- Lists.remove_album(conn.assigns.current_user, list_id, album_id) do
      conn |> put_flash(:info, "Álbum removido da lista.") |> redirect(to: ~p"/lists/#{list.id}")
    end
  end
end

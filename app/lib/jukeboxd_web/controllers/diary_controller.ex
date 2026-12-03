defmodule JukeboxdWeb.DiaryController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Library

  action_fallback JukeboxdWeb.FallbackController

  def create(conn, %{"album_id" => album_id, "diary" => attrs}) when is_map(attrs) do
    case Library.log_entry(conn.assigns.current_user, album_id, attrs) do
      {:ok, _entry} ->
        conn |> put_flash(:info, "Escuta registrada.") |> redirect(to: ~p"/albums/#{album_id}")

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_flash(:error, error_text(changeset))
        |> redirect(to: ~p"/albums/#{album_id}")

      error ->
        error
    end
  end

  def delete(conn, %{"id" => id}) do
    user = conn.assigns.current_user

    with {:ok, _entry} <- Library.delete_entry(user, id) do
      conn
      |> put_flash(:info, "Escuta removida do diário.")
      |> redirect(to: ~p"/@#{user.handle}?#{[tab: "diary"]}")
    end
  end

  defp error_text(changeset) do
    Enum.map_join(changeset.errors, " ", fn {field, {msg, _opts}} ->
      error_message(field, msg)
    end)
  end

  defp error_message(:listened_on, "valor inválido"), do: "A data é inválida."
  defp error_message(:listened_on, msg), do: "A data #{msg}."
  defp error_message(_field, "valor inválido"), do: "A anotação é inválida."
  defp error_message(_field, msg), do: "A anotação #{msg}."
end

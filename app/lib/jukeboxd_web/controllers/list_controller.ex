defmodule JukeboxdWeb.ListController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Lists
  alias Jukeboxd.Lists.AlbumList
  alias JukeboxdWeb.UserAuth

  action_fallback JukeboxdWeb.FallbackController

  def index(conn, %{"filter" => "mine"}) do
    case conn.assigns.current_user do
      nil ->
        UserAuth.require_login(conn, [])

      user ->
        render(conn, :index,
          page_title: "Listas",
          filter: "mine",
          lists: Lists.list_lists_by_user(user.id)
        )
    end
  end

  def index(conn, _params) do
    render(conn, :index, page_title: "Listas", filter: "all", lists: Lists.list_lists())
  end

  def show(conn, %{"id" => id}) do
    with {:ok, list} <- Lists.fetch_list(id) do
      render(conn, :show, page_title: list.title, list: list)
    end
  end

  def new(conn, _params) do
    render_form(conn, :new, nil, Lists.change_list(%AlbumList{}))
  end

  def create(conn, %{"list" => params}) when is_map(params) do
    case Lists.create_list(conn.assigns.current_user, params) do
      {:ok, list} ->
        conn |> put_flash(:info, "Lista criada.") |> redirect(to: ~p"/lists/#{list.id}")

      {:error, %Ecto.Changeset{} = changeset} ->
        conn |> put_status(:unprocessable_entity) |> render_form(:new, nil, changeset)
    end
  end

  def edit(conn, %{"id" => id}) do
    with {:ok, list} <- Lists.fetch_owned_list(conn.assigns.current_user, id) do
      render_form(conn, :edit, list, Lists.change_list(list))
    end
  end

  def update(conn, %{"id" => id, "list" => params}) when is_map(params) do
    user = conn.assigns.current_user

    with {:ok, list} <- Lists.fetch_owned_list(user, id) do
      case Lists.update_list(user, list.id, params) do
        {:ok, list} ->
          conn |> put_flash(:info, "Lista atualizada.") |> redirect(to: ~p"/lists/#{list.id}")

        {:error, %Ecto.Changeset{} = changeset} ->
          conn |> put_status(:unprocessable_entity) |> render_form(:edit, list, changeset)

        error ->
          error
      end
    end
  end

  def delete(conn, %{"id" => id}) do
    with {:ok, _list} <- Lists.delete_list(conn.assigns.current_user, id) do
      conn
      |> put_flash(:info, "Lista apagada.")
      |> redirect(to: ~p"/lists?#{[filter: "mine"]}")
    end
  end

  # list é nil na criação
  defp render_form(conn, template, list, changeset) do
    render(conn, template,
      page_title: if(list, do: "Editar lista", else: "Nova lista"),
      list: list,
      form: Phoenix.Component.to_form(changeset, as: :list)
    )
  end
end

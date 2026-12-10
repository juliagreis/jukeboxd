defmodule Jukeboxd.Repo.Migrations.DeleteDemoLists do
  use Ecto.Migration

  # Três listas de demonstração do site no ar, pelo id; em outro banco não acha nada.
  # Itens, curtidas, seguidores e notificações saem junto (on_delete: :delete_all).
  @ids ~w(075e8d4f-fdc4-4e48-a406-ce393dc65c94 5443a3c7-cebf-4960-8e3d-75bddd3cb8e7 10418d2c-95fc-49d6-8888-665718c287ff)

  def up do
    execute("DELETE FROM lists WHERE id IN (#{Enum.map_join(@ids, ",", &"'#{&1}'")})")
  end

  def down, do: :ok
end

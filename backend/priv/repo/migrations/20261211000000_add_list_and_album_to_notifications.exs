defmodule Jukeboxd.Repo.Migrations.AddListAndAlbumToNotifications do
  use Ecto.Migration

  def change do
    alter table(:notifications) do
      add(:list_id, references(:lists, type: :binary_id, on_delete: :delete_all))
      add(:album_id, references(:albums, type: :binary_id, on_delete: :delete_all))
    end
  end
end

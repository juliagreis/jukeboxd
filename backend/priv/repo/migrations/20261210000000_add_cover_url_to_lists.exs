defmodule Jukeboxd.Repo.Migrations.AddCoverUrlToLists do
  use Ecto.Migration

  def change do
    alter table(:lists) do
      add(:cover_url, :string)
    end
  end
end

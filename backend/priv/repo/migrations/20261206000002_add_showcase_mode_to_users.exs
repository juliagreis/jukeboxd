defmodule Jukeboxd.Repo.Migrations.AddShowcaseModeToUsers do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add(:showcase_mode, :string, default: "latest_rated", null: false)
    end
  end
end

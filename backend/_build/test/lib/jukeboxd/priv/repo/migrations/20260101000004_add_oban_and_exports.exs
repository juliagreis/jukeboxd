defmodule Jukeboxd.Repo.Migrations.AddObanAndExports do
  use Ecto.Migration

  def up do
    Oban.Migration.up()

    create table(:stats_exports, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :year, :integer, null: false
      add :status, :string, null: false, default: "pending"
      add :file_url, :string
      add :error, :text

      timestamps(type: :utc_datetime)
    end

    create index(:stats_exports, [:user_id, :inserted_at])
  end

  def down do
    drop table(:stats_exports)
    Oban.Migration.down(version: 1)
  end
end

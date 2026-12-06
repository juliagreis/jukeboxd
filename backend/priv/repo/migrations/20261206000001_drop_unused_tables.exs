defmodule Jukeboxd.Repo.Migrations.DropUnusedTables do
  use Ecto.Migration

  def up do
    drop_if_exists(table(:stats_exports))
    drop_if_exists(table(:album_artists))
  end

  def down do
    create_if_not_exists table(:album_artists, primary_key: false) do
      add(:album_id, references(:albums, type: :binary_id, on_delete: :delete_all),
        primary_key: true
      )

      add(:artist_id, references(:artists, type: :binary_id, on_delete: :delete_all),
        primary_key: true
      )

      add(:position, :integer, default: 1)
    end

    create_if_not_exists table(:stats_exports, primary_key: false) do
      add(:id, :binary_id, primary_key: true)

      add(:user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false)
      add(:year, :integer, null: false)
      add(:status, :string, null: false, default: "pending")
      add(:file_url, :string)
      add(:error, :text)
      timestamps()
    end

    create_if_not_exists(index(:stats_exports, [:user_id, :inserted_at]))
  end
end

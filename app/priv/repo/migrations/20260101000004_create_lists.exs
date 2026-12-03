defmodule Jukeboxd.Repo.Migrations.CreateLists do
  use Ecto.Migration

  def change do
    create table(:lists, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :title, :string, size: 100, null: false
      add :description, :text
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:lists, [:user_id])

    create table(:list_items, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :list_id, references(:lists, type: :binary_id, on_delete: :delete_all), null: false
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:list_items, [:list_id, :album_id])
    create index(:list_items, [:album_id])
  end
end

defmodule Jukeboxd.Repo.Migrations.CreateUserActivity do
  use Ecto.Migration

  def change do
    create table(:ratings, primary_key: false) do
      add :id, :binary_id, primary_key: true
      # nota em estrelas, de 0.5 a 5.0, de meio em meio
      add :value, :float, null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:ratings, [:user_id, :album_id])
    create index(:ratings, [:album_id])
    create constraint(:ratings, :value_range, check: "value >= 0.5 AND value <= 5")

    create table(:reviews, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :body, :text, null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:reviews, [:user_id, :album_id])
    create index(:reviews, [:album_id, :inserted_at])

    create table(:favorites, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:favorites, [:user_id, :album_id])

    create table(:diary_entries, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :listened_on, :date, null: false
      add :note, :text
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create index(:diary_entries, [:user_id, :listened_on])
  end
end

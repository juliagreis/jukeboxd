defmodule Jukeboxd.Repo.Migrations.CreateUsers do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :handle, :citext, null: false
      add :email, :citext, null: false
      add :password_hash, :string, null: false
      add :bio, :text
      add :avatar_url, :string

      timestamps(type: :utc_datetime)
    end

    # e-mail e handle são sempre gravados em minúsculas pelo changeset
    create unique_index(:users, [:email])
    create unique_index(:users, [:handle])
  end
end

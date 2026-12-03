defmodule Jukeboxd.Repo.Migrations.CreateCatalog do
  use Ecto.Migration

  def change do
    create table(:artists, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :mbid, :string
      add :name, :string, null: false
      add :image_url, :string

      timestamps(type: :utc_datetime)
    end

    # mbid = identificador do MusicBrainz (pode ser nulo para itens cadastrados à mão)
    create unique_index(:artists, [:mbid])
    create index(:artists, [:name])

    create table(:albums, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :mbid, :string
      add :title, :string, null: false
      add :release_year, :integer
      add :genre, :string
      add :cover_url, :string
      add :rating_avg, :float, null: false, default: 0.0
      add :ratings_count, :integer, null: false, default: 0

      add :artist_id, references(:artists, type: :binary_id, on_delete: :restrict), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:albums, [:mbid])
    create index(:albums, [:artist_id])
    create index(:albums, [:genre])
    create index(:albums, [:release_year])

    create table(:tracks, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :position, :integer, null: false
      add :title, :string, null: false
      add :length_seconds, :integer

      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:tracks, [:album_id, :position])
  end
end

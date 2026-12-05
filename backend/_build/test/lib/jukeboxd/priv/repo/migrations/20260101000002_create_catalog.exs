defmodule Jukeboxd.Repo.Migrations.CreateCatalog do
  use Ecto.Migration

  def change do
    create table(:artists, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :mbid, :string
      add :name, :string, null: false
      add :sort_name, :string
      add :image_url, :string

      timestamps(type: :utc_datetime)
    end

    # mbid = identificador do MusicBrainz (pode ser nulo para itens cadastrados à mão)
    create unique_index(:artists, [:mbid])
    create index(:artists, [:name])
    execute "CREATE INDEX artists_name_trgm_idx ON artists USING gin (immutable_unaccent(lower(name)) gin_trgm_ops)"

    create table(:albums, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :mbid, :string
      add :title, :string, null: false
      add :release_year, :integer
      add :primary_type, :string
      add :genre, :string
      add :cover_url, :string
      add :rating_avg, :float, null: false, default: 0.0
      add :ratings_count, :integer, null: false, default: 0
      add :tracks_count, :integer, null: false, default: 0
      add :synced_at, :utc_datetime

      add :artist_id, references(:artists, type: :binary_id, on_delete: :restrict), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:albums, [:mbid])
    create index(:albums, [:artist_id])
    create index(:albums, [:release_year])
    execute "CREATE INDEX albums_title_trgm_idx ON albums USING gin (immutable_unaccent(lower(title)) gin_trgm_ops)"

    create table(:tracks, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :position, :integer, null: false
      add :title, :string, null: false
      add :mbid, :string
      add :disc_number, :integer, null: false, default: 1
      add :length_ms, :integer
      add :length_seconds, :integer

      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:tracks, [:album_id, :position])
    create unique_index(:tracks, [:mbid])

    create table(:genres, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :citext, null: false
      timestamps(type: :utc_datetime)
    end
    create unique_index(:genres, [:name])
    create table(:album_genres, primary_key: false) do
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), primary_key: true
      add :genre_id, references(:genres, type: :binary_id, on_delete: :delete_all), primary_key: true
    end
    create table(:album_artists, primary_key: false) do
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all), primary_key: true
      add :artist_id, references(:artists, type: :binary_id, on_delete: :restrict), primary_key: true
      add :position, :integer, null: false, default: 1
    end
  end
end

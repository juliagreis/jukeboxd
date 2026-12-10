defmodule Jukeboxd.Repo.Migrations.CreateSpotifyConnections do
  use Ecto.Migration

  def change do
    create table(:spotify_connections, primary_key: false) do
      add(:id, :binary_id, primary_key: true)
      add(:user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false)
      # tokens gravados criptografados (Jukeboxd.Spotify.EncryptedString)
      add(:access_token, :text, null: false)
      add(:refresh_token, :text, null: false)
      add(:expires_at, :utc_datetime, null: false)
      add(:spotify_user_id, :string)
      add(:display_name, :string)
      timestamps(type: :utc_datetime)
    end

    create(unique_index(:spotify_connections, [:user_id]))
  end
end

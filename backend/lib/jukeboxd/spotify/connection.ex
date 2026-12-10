defmodule Jukeboxd.Spotify.Connection do
  @moduledoc "Conexão de um usuário com o Spotify (tokens criptografados)."
  use Jukeboxd.Schema

  schema "spotify_connections" do
    field(:access_token, Jukeboxd.Spotify.EncryptedString, redact: true)
    field(:refresh_token, Jukeboxd.Spotify.EncryptedString, redact: true)
    field(:expires_at, :utc_datetime)
    field(:spotify_user_id, :string)
    field(:display_name, :string)
    belongs_to(:user, Jukeboxd.Accounts.User)
    timestamps()
  end
end

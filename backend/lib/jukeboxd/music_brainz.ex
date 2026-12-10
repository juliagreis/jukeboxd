defmodule Jukeboxd.MusicBrainz do
  @moduledoc "Behaviour do cliente MusicBrainz; permite substituição por Mox nos testes."
  @callback search_release_groups(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback search_artists(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback search_recordings(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  @callback release_group(String.t()) :: {:ok, map()} | {:error, term()}
  @callback release_tracks(String.t()) :: {:ok, map()} | {:error, term()}

  @doc "Diz se o Cover Art Archive tem capa frontal para o release-group (`{:ok, true | false}`)."
  @callback cover_exists?(String.t()) :: {:ok, boolean()} | {:error, term()}

  def client,
    do: Application.get_env(:jukeboxd, :music_brainz_client, Jukeboxd.MusicBrainz.Client)
end

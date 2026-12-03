defmodule JukeboxdWeb.JukeboxdComponents do
  @moduledoc "Componentes e formatos próprios do Jukeboxd."

  @doc "Duração da faixa: 241 vira \"4:01\"."
  def format_duration(nil), do: "–"

  def format_duration(seconds) do
    "#{div(seconds, 60)}:#{String.pad_leading("#{rem(seconds, 60)}", 2, "0")}"
  end

  # imagens padrão para quem não tem foto ou capa
  def avatar_url(user),
    do: user.avatar_url || "https://picsum.photos/seed/#{user.handle}/200/200"

  def cover_url(album),
    do: album.cover_url || "https://picsum.photos/seed/album-#{album.id}/500/500"

  def artist_image_url(artist),
    do: artist.image_url || "https://picsum.photos/seed/artist-#{artist.id}/300/300"
end

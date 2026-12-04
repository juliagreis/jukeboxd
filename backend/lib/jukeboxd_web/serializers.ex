defmodule JukeboxdWeb.Serializers do
  @moduledoc """
  Converte structs Ecto no JSON que o front-end espera. Os nomes dos campos
  seguem o formato de `js/data.js` (camelCase), para que os renderizadores do
  front funcionem sem mudanças.
  """

  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.{Album, Artist, Track}

  def user(%User{} = u) do
    %{
      id: u.id,
      name: u.name,
      handle: "@" <> u.handle,
      avatar: u.avatar_url || "https://picsum.photos/seed/#{u.handle}/200/200",
      bio: u.bio,
      joined: u.inserted_at.year
    }
  end

  @doc "Usuário logado: inclui o e-mail (que nunca aparece no perfil público)."
  def me(%User{} = u), do: Map.put(user(u), :email, u.email)

  @doc "O álbum precisa estar com `:artist` carregado."
  def album(%Album{} = a, extras \\ %{}) do
    Map.merge(
      %{
        id: a.id,
        title: a.title,
        artist: a.artist.name,
        artistId: a.artist_id,
        year: a.release_year,
        cover: a.cover_url || "https://picsum.photos/seed/album-#{a.id}/500/500",
        rating: a.rating_avg,
        ratingsCount: a.ratings_count,
        genre: a.genre
      },
      extras
    )
  end

  def artist(%Artist{} = ar) do
    %{
      id: ar.id,
      name: ar.name,
      image: ar.image_url || "https://picsum.photos/seed/artist-#{ar.id}/300/300"
    }
  end

  def track(%Track{} = t),
    do: %{
      n: t.position,
      title: t.title,
      len: format_length(t.length_ms || (t.length_seconds && t.length_seconds * 1000))
    }

  def review(%{review: r, user: u, album: a, artist: ar, rating: rating} = entry) do
    %{
      id: r.id,
      userId: u.id,
      albumId: r.album_id,
      rating: rating && rating / 2,
      date: DateTime.to_iso8601(r.inserted_at),
      body: r.body,
      user: user(u),
      album: album(%{a | artist: ar}),
      likesCount: Map.get(entry, :likes_count, 0),
      commentsCount: Map.get(entry, :comments_count, 0),
      liked: Map.get(entry, :liked, false)
    }
  end

  def comment(%{comment: c, user: u}) do
    %{
      id: c.id,
      reviewId: c.review_id,
      body: c.body,
      date: DateTime.to_iso8601(c.inserted_at),
      user: user(u)
    }
  end

  def diary_entry(%{entry: e, album: a, artist: ar, rating: rating}) do
    %{
      id: e.id,
      date: Date.to_iso8601(e.listened_on),
      note: e.note,
      rating: rating && rating / 2,
      albumId: e.album_id,
      album: album(%{a | artist: ar})
    }
  end

  defp format_length(nil), do: nil

  defp format_length(milliseconds) do
    seconds = div(milliseconds, 1000)
    secs = seconds |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")
    "#{div(seconds, 60)}:#{secs}"
  end
end

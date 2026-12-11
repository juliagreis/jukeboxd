defmodule JukeboxdWeb.Serializers do
  @moduledoc """
  Converte structs Ecto no JSON que o front-end espera. Os nomes dos campos
  seguem o formato de `js/data.js` (camelCase), para que os renderizadores do
  front funcionem sem mudanças.
  """

  alias Jukeboxd.Accounts.User
  alias Jukeboxd.Catalog.{Album, Artist, Track}
  alias Jukeboxd.{Lists, Social}

  def user(%User{} = u) do
    %{
      id: u.id,
      name: u.name,
      handle: "@" <> u.handle,
      avatar: u.avatar_url || "/images/avatar-placeholder.svg",
      bio: u.bio,
      showcaseMode: u.showcase_mode || "latest_rated",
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
        cover: a.cover_url || "/images/cover-placeholder.svg",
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
      image: ar.image_url || "/images/artist-placeholder.svg"
    }
  end

  def track(%Track{} = t),
    do: %{
      # sem o id o front não monta o link para a página da faixa
      id: t.id,
      n: t.position,
      title: t.title,
      len: format_length(t.length_ms || (t.length_seconds && t.length_seconds * 1000))
    }

  def track_detail(%Track{} = track, extras \\ %{}) do
    album_record = track.album

    Map.merge(
      %{
        id: track.id,
        title: track.title,
        position: track.position,
        length:
          format_length(track.length_ms || (track.length_seconds && track.length_seconds * 1000)),
        albumId: album_record.id,
        album: album(%{album_record | artist: album_record.artist})
      },
      extras
    )
  end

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

  def track_review(%{review: r, user: u, track: t, album: a, artist: ar, rating: rating} = entry) do
    %{
      id: r.id,
      userId: u.id,
      trackId: t.id,
      albumId: a.id,
      rating: rating && rating / 2,
      date: DateTime.to_iso8601(r.inserted_at),
      body: r.body,
      user: user(u),
      track: track_detail(%{t | album: %{a | artist: ar}}),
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

  def track_diary_entry(%{entry: entry, track: track, album: album_record, artist: artist}),
    do: %{
      id: entry.id,
      date: Date.to_iso8601(entry.listened_on),
      note: entry.note,
      rating: nil,
      trackId: track.id,
      albumId: album_record.id,
      track: track_detail(%{track | album: %{album_record | artist: artist}}),
      album: album(%{album_record | artist: artist})
    }

  defp format_length(nil), do: nil

  defp format_length(milliseconds) do
    seconds = div(milliseconds, 1000)
    secs = seconds |> rem(60) |> Integer.to_string() |> String.pad_leading(2, "0")
    "#{div(seconds, 60)}:#{secs}"
  end

  @doc "Listas com `covers` (até 4 capas de álbum), para o mosaico quando não há capa própria."
  def lists(lists) do
    covers = lists |> Enum.map(& &1.id) |> Lists.preview_covers()
    Enum.map(lists, &(&1 |> list() |> Map.put(:covers, Map.get(covers, &1.id, []))))
  end

  def list(list),
    do: %{
      id: list.id,
      title: list.title,
      description: list.description,
      isPublic: list.is_public,
      kind: list.kind,
      ranked: list.ranked,
      cover: list.cover_url,
      likesCount: list.likes_count,
      itemsCount: list.items_count,
      userId: list.user_id
    }

  @doc "Pessoas com `following`: se quem está vendo segue cada uma."
  def people(viewer, users) do
    followed = Social.followed_ids(viewer, Enum.map(users, & &1.id))
    Enum.map(users, &Map.put(user(&1), :following, &1.id in followed))
  end

  def compatibility(result), do: %{result | shared: Enum.map(result.shared, &album/1)}

  def feed_item(%{activity: a, metadata: metadata, review: review}) do
    item = %{
      id: a.id,
      actor: user(a.actor),
      verb: a.verb,
      targetType: a.target_type,
      targetId: a.target_id,
      metadata: metadata,
      insertedAt: a.inserted_at
    }

    if review,
      do:
        Map.put(item, :review, %{
          id: a.target_id,
          likesCount: review.likes_count,
          commentsCount: review.comments_count,
          liked: review.liked
        }),
      else: item
  end
end

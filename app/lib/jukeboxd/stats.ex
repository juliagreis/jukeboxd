defmodule Jukeboxd.Stats do
  @moduledoc "Estatísticas de escuta de um usuário, por ano."

  import Ecto.Query, warn: false

  alias Jukeboxd.Repo
  alias Jukeboxd.Catalog.Album
  alias Jukeboxd.Library.DiaryEntry
  alias Jukeboxd.Reviews.Rating

  @months ~w(Jan Fev Mar Abr Mai Jun Jul Ago Set Out Nov Dez)
  @top 5

  @doc "Aceita só um ano de quatro dígitos entre 1900 e 2100; o resto vira o ano atual."
  def parse_year(param) do
    with true <- is_binary(param) and param =~ ~r/\A\d{4}\z/,
         year when year in 1900..2100 <- String.to_integer(param) do
      year
    else
      _ -> current_year()
    end
  end

  @doc "Anos com escutas ou notas, do mais novo ao mais antigo. Sempre inclui o ano atual."
  def available_years(user_id) do
    listened =
      Repo.all(
        from e in DiaryEntry,
          where: e.user_id == ^user_id,
          select: fragment("date_part('year', ?)::int", e.listened_on)
      )

    rated =
      Repo.all(
        from r in Rating,
          where: r.user_id == ^user_id,
          select: fragment("date_part('year', ?)::int", r.inserted_at)
      )

    Enum.uniq([current_year() | listened ++ rated]) |> Enum.sort(:desc)
  end

  @doc """
  Números do ano. As escutas vêm de `listened_on`; a nota usa o ano em que foi dada pela
  primeira vez, então trocar a nota não muda o ano.
  """
  def for_year(user_id, year) do
    # shortcut: agrupa em memória, serve para um diário pessoal; usar SQL se ficar grande
    rows = year_rows(user_id, year)

    %{
      plays: length(rows),
      albums: rows |> Enum.uniq_by(& &1.album.id) |> length(),
      artists: rows |> Enum.uniq_by(& &1.artist.id) |> length(),
      avg_rating: avg_rating(user_id, year),
      months: months(rows),
      genres: genres(rows),
      top_albums: top_albums(rows),
      top_artists: top_artists(rows),
      top_rated: top_rated(user_id, year)
    }
  end

  defp current_year, do: DiaryEntry.today().year

  defp year_rows(user_id, year) do
    Repo.all(
      from e in DiaryEntry,
        join: a in Album,
        on: a.id == e.album_id,
        join: ar in assoc(a, :artist),
        where: e.user_id == ^user_id,
        where:
          e.listened_on >= ^Date.new!(year, 1, 1) and e.listened_on <= ^Date.new!(year, 12, 31),
        select: %{date: e.listened_on, album: a, artist: ar}
    )
  end

  defp rating_query(user_id, year) do
    from r in Rating,
      where: r.user_id == ^user_id,
      where: r.inserted_at >= ^NaiveDateTime.new!(year, 1, 1, 0, 0, 0),
      where: r.inserted_at < ^NaiveDateTime.new!(year + 1, 1, 1, 0, 0, 0)
  end

  defp avg_rating(user_id, year) do
    Repo.one(from r in rating_query(user_id, year), select: avg(r.value)) || 0.0
  end

  defp months(rows) do
    counts = Enum.frequencies_by(rows, & &1.date.month)
    for {label, month} <- Enum.with_index(@months, 1), do: {label, Map.get(counts, month, 0)}
  end

  defp genres(rows) do
    counts =
      rows
      |> Enum.map(& &1.album.genre)
      |> Enum.reject(&is_nil/1)
      |> Enum.frequencies()

    total = Enum.sum(Map.values(counts))

    counts
    |> Enum.sort_by(fn {name, n} -> {-n, name} end)
    |> Enum.take(@top)
    |> Enum.map(fn {name, n} -> %{name: name, pct: round(n * 100 / total)} end)
  end

  defp top_albums(rows) do
    rows
    |> Enum.group_by(& &1.album.id)
    |> Enum.map(fn {_id, [row | _] = group} ->
      %{album: row.album, artist: row.artist, plays: length(group)}
    end)
    |> Enum.sort_by(&{-&1.plays, &1.album.title, &1.album.id})
    |> Enum.take(@top)
  end

  defp top_artists(rows) do
    rows
    |> Enum.group_by(& &1.artist.id)
    |> Enum.map(fn {_id, [row | _] = group} ->
      albums = group |> Enum.uniq_by(& &1.album.id) |> length()
      %{artist: row.artist, plays: length(group), albums_count: albums}
    end)
    |> Enum.sort_by(&{-&1.plays, &1.artist.name, &1.artist.id})
    |> Enum.take(@top)
  end

  defp top_rated(user_id, year) do
    Repo.all(
      from r in rating_query(user_id, year),
        join: a in Album,
        on: a.id == r.album_id,
        join: ar in assoc(a, :artist),
        order_by: [desc: r.value, desc: r.inserted_at, asc: r.id],
        limit: @top,
        select: %{album: a, artist: ar, value: r.value}
    )
  end
end

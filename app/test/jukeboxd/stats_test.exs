defmodule Jukeboxd.StatsTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.{Library, Repo, Reviews, Stats}
  alias Jukeboxd.Reviews.Rating

  setup do
    user = user_fixture()
    this_year = Library.today().year
    {:ok, user: user, year: this_year}
  end

  defp listen(user, album, date), do: Library.log_entry(user, album.id, %{"listened_on" => date})

  defp rate_in(user, album, value, year) do
    {:ok, _} = Reviews.rate_album(user, album.id, value)
    at = NaiveDateTime.new!(year, 6, 1, 12, 0, 0)

    Repo.update_all(
      from(r in Rating, where: r.user_id == ^user.id and r.album_id == ^album.id),
      set: [inserted_at: at]
    )
  end

  test "ano sem dados devolve zeros e listas vazias, sem dividir por zero", %{user: user, year: y} do
    stats = Stats.for_year(user.id, y)
    assert %{plays: 0, albums: 0, artists: 0, genres: [], top_albums: []} = stats
    assert stats.avg_rating == 0.0
    assert stats.top_artists == [] and stats.top_rated == []
    assert length(stats.months) == 12
    assert Enum.all?(stats.months, fn {_label, n} -> n == 0 end)
  end

  test "conta escutas do ano por mês, álbum, artista e gênero", %{user: user, year: atual} do
    # ano passado, para poder usar 31/12 sem cair no futuro
    y = atual - 1
    artista = artist_fixture(%{name: "Ana"})
    a = album_fixture(%{title: "A", artist_id: artista.id, genre: "Folk"})
    b = album_fixture(%{title: "B", artist_id: artista.id, genre: "Folk"})
    c = album_fixture(%{title: "C", genre: "Jazz"})
    d = album_fixture(%{title: "D", genre: nil})

    for {album, date} <- [
          {a, "#{y}-01-05"},
          {a, "#{y}-01-20"},
          {b, "#{y}-03-02"},
          {c, "#{y}-12-31"},
          {d, "#{y}-02-01"},
          {a, "#{y - 1}-12-31"},
          {a, "#{y + 1}-01-01"}
        ] do
      {:ok, _} = listen(user, album, date)
    end

    stats = Stats.for_year(user.id, y)
    assert %{plays: 5, albums: 4, artists: 3} = stats
    assert {"Jan", 2} = Enum.at(stats.months, 0)
    assert {"Mar", 1} = Enum.at(stats.months, 2)
    assert {"Dez", 1} = Enum.at(stats.months, 11)
    assert [%{name: "Folk", pct: 75}, %{name: "Jazz", pct: 25}] = stats.genres
    assert [%{album: %{title: "A"}, plays: 2} | _] = stats.top_albums
    assert [%{artist: %{name: "Ana"}, plays: 3, albums_count: 2} | _] = stats.top_artists
    assert Stats.for_year(user.id, y - 1).plays == 1
  end

  test "não mistura escutas de outro usuário", %{user: user, year: y} do
    {:ok, _} = listen(user_fixture(), album_fixture(), "#{y}-02-02")
    assert Stats.for_year(user.id, y).plays == 0
  end

  test "nota média e melhores usam o ano da nota, não o da escuta", %{user: user, year: y} do
    a = album_fixture(%{title: "A"})
    b = album_fixture(%{title: "B"})
    c = album_fixture(%{title: "C"})
    rate_in(user, a, 5, y)
    rate_in(user, b, 3, y)
    rate_in(user, c, 1, y - 1)
    {:ok, _} = listen(user, c, "#{y}-02-02")

    stats = Stats.for_year(user.id, y)
    assert stats.avg_rating == 4.0
    assert [%{value: 5.0, album: %{title: "A"}}, %{value: 3.0}] = stats.top_rated
    assert Stats.for_year(user.id, y - 1).avg_rating == 1.0

    # trocar a nota não muda o ano dela
    {:ok, _} = Reviews.rate_album(user, c.id, 2)
    assert Stats.for_year(user.id, y - 1).avg_rating == 2.0
    assert Stats.for_year(user.id, y).avg_rating == 4.0
  end

  test "available_years traz o atual e os anos com dados, do mais novo ao mais antigo", %{
    user: user,
    year: y
  } do
    assert Stats.available_years(user.id) == [y]
    {:ok, _} = listen(user, album_fixture(), "#{y - 2}-05-05")
    rate_in(user, album_fixture(), 4, y - 1)
    assert Stats.available_years(user.id) == [y, y - 1, y - 2]
  end

  test "parse_year aceita só ano de quatro dígitos entre 1900 e 2100", %{year: y} do
    assert Stats.parse_year("2024") == 2024
    assert Stats.parse_year("1900") == 1900
    assert Stats.parse_year("2100") == 2100

    for bad <- [
          "abc",
          "99999",
          "1899",
          "2101",
          "",
          " 2024",
          "2024 ",
          "+2024",
          "2024\n",
          "20\0" <> "24",
          nil,
          %{"a" => "1"},
          ["2024"],
          2024
        ] do
      assert Stats.parse_year(bad) == y
    end
  end
end

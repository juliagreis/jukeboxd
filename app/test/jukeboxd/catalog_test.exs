defmodule Jukeboxd.CatalogTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.Catalog

  defp titles(albums), do: Enum.map(albums, & &1.title)

  test "fetch_album/1 devolve not_found para id inexistente ou malformado" do
    album = album_fixture()
    assert {:ok, %{artist: %{name: "Artista"}}} = Catalog.fetch_album(album.id)
    assert {:error, :not_found} = Catalog.fetch_album(Ecto.UUID.generate())
    assert {:error, :not_found} = Catalog.fetch_album("abc")
  end

  describe "list_albums/1" do
    test "relevância: título que começa com o termo vem primeiro" do
      album_fixture(%{title: "A Maré"})
      album_fixture(%{title: "Maré Vazia"})
      assert titles(Catalog.list_albums(%{"q" => "maré"})) == ["Maré Vazia", "A Maré"]
    end

    test "% e _ são texto comum" do
      album_fixture(%{title: "100% puro"})
      album_fixture(%{title: "sem_espaço"})
      album_fixture(%{title: "Outro"})
      assert titles(Catalog.list_albums(%{"q" => "%"})) == ["100% puro"]
      assert titles(Catalog.list_albums(%{"q" => "_"})) == ["sem_espaço"]
    end

    test "caractere nulo, espaços e valor que não é texto não quebram a busca" do
      album_fixture(%{title: "Latão"})
      assert titles(Catalog.list_albums(%{"q" => " la\0tão "})) == ["Latão"]
      assert titles(Catalog.list_albums(%{"q" => %{"a" => "b"}})) == ["Latão"]
      assert titles(Catalog.list_albums(%{"genre" => "Folk\0"})) == ["Latão"]
    end

    test "filtra gênero e ordena por nota e ano, com ano vazio no fim e empate por título" do
      album_fixture(%{title: "B", release_year: 2020, rating_avg: 3.0})
      album_fixture(%{title: "A", release_year: 2020, rating_avg: 3.0})
      album_fixture(%{title: "Sem ano", release_year: nil, rating_avg: 5.0})
      album_fixture(%{title: "Jazz", genre: "Jazz"})

      assert titles(Catalog.list_albums(%{"genre" => "Jazz"})) == ["Jazz"]

      folk = %{"genre" => "Folk"}

      assert titles(Catalog.list_albums(Map.put(folk, "sort", "year"))) == ["A", "B", "Sem ano"]
      assert titles(Catalog.list_albums(Map.put(folk, "sort", "rating"))) == ["Sem ano", "A", "B"]
      assert titles(Catalog.list_albums(Map.put(folk, "sort", "xyz"))) == ["A", "B", "Sem ano"]
      assert Catalog.list_genres() == ["Folk", "Jazz"]
    end

    test "busca também pelo nome do artista" do
      album_fixture(%{title: "X", artist_id: artist_fixture(%{name: "Rio Marrom"}).id})
      assert titles(Catalog.list_albums(%{"q" => "rio m"})) == ["X"]
    end
  end

  test "related_albums/1 limita e no mesmo gênero exclui só o próprio álbum" do
    album = album_fixture(%{title: "Principal"})
    for n <- 1..5, do: album_fixture(%{title: "Irmão #{n}", artist_id: album.artist_id})

    related = Catalog.related_albums(album)
    assert length(related.more_from_artist) == 3
    assert length(related.same_genre) == 4
    refute "Principal" in titles(related.more_from_artist ++ related.same_genre)

    assert %{same_genre: []} = Catalog.related_albums(%{album | genre: nil})
  end

  test "top_rated, most_rated e newest" do
    album_fixture(%{title: "Sem nota", release_year: 2025})
    album_fixture(%{title: "Boa", rating_avg: 5.0, ratings_count: 1})
    album_fixture(%{title: "Popular", rating_avg: 3.0, ratings_count: 9, release_year: nil})

    assert titles(Catalog.top_rated(6)) == ["Boa", "Popular"]
    assert titles(Catalog.most_rated(2)) == ["Popular", "Boa"]
    assert titles(Catalog.newest(6)) == ["Sem nota", "Boa", "Popular"]
  end

  test "faixas em ordem e buscas de faixa e artista" do
    album = album_fixture()
    track_fixture(album, %{position: 2, title: "Segunda"})
    track_fixture(album, %{position: 1, title: "Primeira"})
    artist_fixture(%{name: "Sem Disco"})

    assert Enum.map(Catalog.list_tracks(album.id), & &1.title) == ["Primeira", "Segunda"]
    assert [%{album: %{artist: %{name: "Artista"}}}] = Catalog.search_tracks("segu")
    assert [%{albums_count: 1}] = Catalog.search_artists("artista")
    assert [%{albums_count: 0}] = Catalog.search_artists("sem disco")
  end
end

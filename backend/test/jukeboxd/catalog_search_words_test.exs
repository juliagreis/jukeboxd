defmodule Jukeboxd.CatalogSearchWordsTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.Catalog
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  setup do
    artist = Repo.insert!(%Artist{name: "Menos É Mais"})
    album = Repo.insert!(%Album{title: "MOLHO", artist_id: artist.id})
    other = Repo.insert!(%Artist{name: "Outra Banda"})
    Repo.insert!(%Album{title: "Molho Verde", artist_id: other.id})
    %{album: album}
  end

  defp titles(q), do: Catalog.list_albums(%{"q" => q}) |> Enum.map(& &1.title)

  test "título + artista acha o álbum, sem acento nem caixa", %{album: album} do
    assert titles("MOLHO Menos É Mais") == [album.title]
    assert titles("molho menos e mais") == [album.title]
    assert titles("Menos Mais molho") == [album.title]
  end

  # Álbum sem ano (show importado do MusicBrainz) aparecia no topo de "Mais recentes".
  test "ordenar por ano ou nota deixa os sem ano e sem nota no fim" do
    artist = Repo.insert!(%Artist{name: "Banda Anos"})
    Repo.insert!(%Album{title: "Sem Ano", artist_id: artist.id})

    Repo.insert!(%Album{
      title: "Recente",
      artist_id: artist.id,
      release_year: 2025,
      rating_avg: 8.0
    })

    Repo.insert!(%Album{title: "Antigo", artist_id: artist.id, release_year: 1985})

    by = fn sort ->
      Catalog.list_albums(%{"q" => "Banda Anos", "sort" => sort}) |> Enum.map(& &1.title)
    end

    assert by.("year") == ["Recente", "Antigo", "Sem Ano"]
    assert hd(by.("rating")) == "Recente"
  end

  test "uma palavra segue como antes" do
    assert Enum.sort(titles("molho")) == ["MOLHO", "Molho Verde"]
    assert titles("verde") == ["Molho Verde"]
    assert titles("palavra inexistente") == []
  end

  test "artistas e faixas também aceitam várias palavras", %{album: album} do
    assert [%{name: "Menos É Mais"}] = Catalog.list_artists(%{"q" => "menos e mais"})
    Repo.insert!(%Jukeboxd.Catalog.Track{album_id: album.id, title: "Tempero", position: 1})
    assert [{%{title: "Tempero"}, _, _}] = Catalog.search_tracks("tempero menos")
  end

  test "busca local responde rápido", %{album: _} do
    {micros, _} = :timer.tc(fn -> titles("molho menos e mais") end)
    assert micros < 200_000
  end
end

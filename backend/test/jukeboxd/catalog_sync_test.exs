defmodule Jukeboxd.CatalogSyncTest do
  use Jukeboxd.DataCase, async: true

  import Mox

  alias Jukeboxd.Catalog.Sync

  setup :verify_on_exit!

  defp group(id, title) do
    %{
      "id" => id,
      "title" => title,
      "primary-type" => "Album",
      "first-release-date" => "1991",
      "genres" => [%{"name" => "rock", "count" => 3}],
      "artist-credit" => [%{"name" => "Banda", "artist" => %{"id" => "artist-1"}}],
      "releases" => []
    }
  end

  setup do
    stub(Jukeboxd.MusicBrainzMock, :cover_exists?, fn _ -> {:ok, true} end)
    :ok
  end

  # Antes, o segundo álbum com um gênero já existente quebrava a FK de album_genres (erro 500).
  test "dois álbuns com o mesmo gênero sincronizam sem erro" do
    expect(Jukeboxd.MusicBrainzMock, :release_group, 2, fn id ->
      {:ok, group(id, "Disco " <> id)}
    end)

    assert {:ok, _} = Sync.sync_release_group("rg-a")
    assert {:ok, _} = Sync.sync_release_group("rg-b")
    assert Repo.aggregate("album_genres", :count) == 2
    assert Repo.aggregate("genres", :count) == 1
  end

  describe "capa do Cover Art Archive" do
    defp cover_of(mbid) do
      {:ok, album} = Sync.sync_release_group(mbid)
      album.cover_url
    end

    setup do
      stub(Jukeboxd.MusicBrainzMock, :release_group, fn id -> {:ok, group(id, "Disco " <> id)} end)

      :ok
    end

    test "grava a URL quando o CAA tem capa" do
      assert cover_of("rg-com") == "https://coverartarchive.org/release-group/rg-com/front-500"
    end

    test "grava nil quando o CAA responde 404" do
      stub(Jukeboxd.MusicBrainzMock, :cover_exists?, fn _ -> {:ok, false} end)
      assert cover_of("rg-sem") == nil
    end

    test "mantém a URL quando o CAA está fora do ar" do
      stub(Jukeboxd.MusicBrainzMock, :cover_exists?, fn _ -> {:error, :timeout} end)
      assert cover_of("rg-erro") =~ "rg-erro/front-500"
    end

    test "busca verifica a capa de cada resultado" do
      stub(Jukeboxd.MusicBrainzMock, :cover_exists?, fn id -> {:ok, id == "rg-1"} end)
      hits = [group("rg-1", "A"), group("rg-2", "B")]
      assert [{:ok, a}, {:ok, b}] = Sync.upsert_search_hits(hits)
      assert a.cover_url && is_nil(b.cover_url)
    end
  end
end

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
end

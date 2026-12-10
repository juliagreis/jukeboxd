defmodule JukeboxdWeb.SearchImportTest do
  # O fallback do Cachex roda em outro processo, então o mock precisa ser global.
  use JukeboxdWeb.ConnCase, async: false

  import Mox

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    stub(Jukeboxd.MusicBrainzMock, :cover_exists?, fn _ -> {:ok, true} end)
    :ok
  end

  defp group(id, title, secondary \\ []) do
    %{
      "id" => id,
      "title" => title,
      "primary-type" => "Album",
      "secondary-types" => secondary,
      "first-release-date" => "1997-01-20",
      "artist-credit" => [%{"name" => "Duo Teste", "artist" => %{"id" => "artist-mbid-1"}}]
    }
  end

  test "busca importa do MusicBrainz, sem duplicar e sem bootlegs fora do termo", %{conn: conn} do
    term = "duo teste #{System.unique_integer([:positive])}"

    # 1ª consulta: texto livre; 2ª: discografia oficial do artista.
    expect(Jukeboxd.MusicBrainzMock, :search_release_groups, 2, fn
      ^term, _opts ->
        {:ok,
         %{
           "release-groups" => [
             group("rg-1", "Lar"),
             group("rg-2", "Ao Vivo em Viçosa", ["Live"])
           ]
         }}

      "artist:" <> _, _opts ->
        {:ok, %{"release-groups" => [group("rg-1", "Lar"), group("rg-3", "Segundo Disco")]}}
    end)

    conn |> get("/api/search", %{"q" => term}) |> json_response(200)

    # "Lar" veio nas duas consultas e entra uma vez; o ao vivo não bate com o termo e fica de fora.
    imported = Jukeboxd.Repo.all(Jukeboxd.Catalog.Album) |> Enum.map(& &1.title) |> Enum.sort()
    assert imported == ["Lar", "Segundo Disco"]
  end
end

defmodule JukeboxdWeb.SearchImportTest do
  # A importação roda em outro processo, então o mock precisa ser global.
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

  defp wait_done(term, tries \\ 100) do
    key = {:music_brainz_search, String.downcase(term)}

    case Cachex.get(:jukeboxd_cache, key) do
      {:ok, :done} ->
        :ok

      _ when tries > 0 ->
        Process.sleep(20)
        wait_done(term, tries - 1)

      _ ->
        flunk("importação não terminou")
    end
  end

  test "importa em segundo plano, sem duplicar nem trazer bootlegs fora do termo", %{conn: conn} do
    term = "duo teste #{System.unique_integer([:positive])}"
    test_pid = self()

    # 1ª consulta: texto livre; 2ª: discografia oficial do artista. Demora para provar que a
    # resposta HTTP não espera o MusicBrainz.
    stub(Jukeboxd.MusicBrainzMock, :search_release_groups, fn
      ^term, _opts ->
        send(test_pid, :mb_called)
        Process.sleep(300)

        {:ok,
         %{
           "release-groups" => [
             group("rg-1", "Lar"),
             group("rg-2", "Ao Vivo em Viçosa", ["Live"])
           ]
         }}

      "artist:" <> _, _opts ->
        {:ok, %{"release-groups" => [group("rg-1", "Lar"), group("rg-3", "Segundo Disco")]}}

      # importações de outros testes que ainda estejam rodando
      _other, _opts ->
        {:error, :stray}
    end)

    {micros, body} =
      :timer.tc(fn -> conn |> get("/api/search", %{"q" => term}) |> json_response(200) end)

    assert micros < 250_000
    assert body["importing"] == true
    assert body["data"]["albums"] == []

    # mesmo termo (caixa e espaços diferentes) durante a importação: não dispara de novo
    again =
      conn |> get("/api/search", %{"q" => "  " <> String.upcase(term)}) |> json_response(200)

    assert again["importing"] == true

    wait_done(term)
    assert_received :mb_called
    refute_received :mb_called

    # "Lar" veio nas duas consultas e entra uma vez; o ao vivo não bate com o termo e fica de fora.
    imported = Jukeboxd.Repo.all(Jukeboxd.Catalog.Album) |> Enum.map(& &1.title) |> Enum.sort()
    assert imported == ["Lar", "Segundo Disco"]

    done = conn |> get("/api/search", %{"q" => term}) |> json_response(200)
    assert done["importing"] == false

    found =
      conn
      |> get("/api/search", %{"q" => "Segundo Disco", "type" => "albums"})
      |> json_response(200)

    assert [%{"title" => "Segundo Disco"}] = found["data"]["albums"]
  end

  test "capa 404 vira nil depois da gravação e sem termo não importa", %{conn: conn} do
    term = "sem capa #{System.unique_integer([:positive])}"
    stub(Jukeboxd.MusicBrainzMock, :cover_exists?, fn _ -> {:ok, false} end)

    stub(Jukeboxd.MusicBrainzMock, :search_release_groups, fn _q, _o ->
      {:ok, %{"release-groups" => [group("rg-9", term)]}}
    end)

    assert conn
           |> get("/api/search", %{"q" => term})
           |> json_response(200)
           |> Map.fetch!("importing")

    wait_done(term)
    # a conferência da capa roda depois da gravação; olha só o álbum deste termo, porque a
    # importação em segundo plano do teste anterior pode terminar durante este
    assert Enum.any?(1..100, fn _ ->
             match?(%{cover_url: nil}, Jukeboxd.Repo.get_by(Jukeboxd.Catalog.Album, title: term)) or
               (Process.sleep(20) && false)
           end)

    assert conn
           |> get("/api/search", %{"type" => "albums"})
           |> json_response(200)
           |> Map.fetch!("importing") == false
  end

  test "sem capa no Cover Art Archive, grava a da Deezer", %{conn: conn} do
    term = "so na deezer #{System.unique_integer([:positive])}"
    stub(Jukeboxd.MusicBrainzMock, :cover_exists?, fn _ -> {:ok, false} end)

    stub(Jukeboxd.MusicBrainzMock, :search_release_groups, fn _q, _o ->
      {:ok, %{"release-groups" => [group("rg-dz", term)]}}
    end)

    stub(Jukeboxd.DeezerMock, :search_albums, fn ^term, "Duo Teste" ->
      {:ok,
       [
         %{
           "title" => term,
           "artist" => %{"name" => "Duo Teste"},
           "cover_xl" => "https://dz/c.jpg"
         }
       ]}
    end)

    conn |> get("/api/search", %{"q" => term}) |> json_response(200)
    wait_done(term)

    assert Enum.any?(1..100, fn _ ->
             match?(
               %{cover_url: "https://dz/c.jpg"},
               Jukeboxd.Repo.get_by(Jukeboxd.Catalog.Album, title: term)
             ) or (Process.sleep(20) && false)
           end)
  end
end

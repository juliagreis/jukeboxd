defmodule Jukeboxd.DeezerTest do
  use JukeboxdWeb.ConnCase, async: true

  import Mox
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.{Deezer, Repo}

  setup :verify_on_exit!

  defp hit(title, artist, cover),
    do: %{"title" => title, "artist" => %{"name" => artist}, "cover_xl" => cover}

  test "aceita só o álbum com o mesmo título e artista, sem acento nem sufixo" do
    n = System.unique_integer([:positive])

    expect(Jukeboxd.DeezerMock, :search_albums, fn _, _ ->
      {:ok,
       [
         hit("Outro Disco #{n}", "Gal Costa", "https://dz/errado.jpg"),
         hit("Divino Maravilhoso #{n} (Ao Vivo)", "Gal Costa", "https://dz/certo.jpg")
       ]}
    end)

    assert Deezer.cover_url("Divino maravilhoso #{n}", "Gal Costa") == "https://dz/certo.jpg"

    expect(Jukeboxd.DeezerMock, :search_albums, fn _, _ ->
      {:ok, [hit("Nova #{n}", "Outra Pessoa", "https://dz/x.jpg")]}
    end)

    assert Deezer.cover_url("Nova #{n}", "Hamilton de Holanda") == nil
  end

  test "erro da Deezer vira nil e não fica em cache" do
    n = System.unique_integer([:positive])
    expect(Jukeboxd.DeezerMock, :search_albums, fn _, _ -> {:error, :timeout} end)
    assert Deezer.cover_url("Falha #{n}", "Banda") == nil

    expect(Jukeboxd.DeezerMock, :search_albums, fn _, _ ->
      {:ok, [hit("Falha #{n}", "Banda", "https://dz/f.jpg")]}
    end)

    assert Deezer.cover_url("Falha #{n}", "Banda") == "https://dz/f.jpg"
  end

  test "a página de um álbum sem capa busca na Deezer e grava", %{conn: conn} do
    n = System.unique_integer([:positive])
    artist = Repo.insert!(%Artist{name: "Hamilton de Holanda #{n}"})

    album =
      Repo.insert!(%Album{
        title: "Nova #{n}",
        artist_id: artist.id,
        synced_at: DateTime.utc_now(:second)
      })

    expect(Jukeboxd.DeezerMock, :search_albums, fn _, _ ->
      {:ok, [hit("NOVA #{n}", "Hamilton De Holanda #{n}", "https://dz/nova.jpg")]}
    end)

    assert %{"data" => %{"cover" => "https://dz/nova.jpg"}} =
             conn |> get("/api/albums/#{album.id}") |> json_response(200)

    assert Repo.get!(Album, album.id).cover_url == "https://dz/nova.jpg"
  end

  test "/api/covers/:mbid troca a capa quebrada pela da Deezer, ou cai no placeholder", %{
    conn: conn
  } do
    n = System.unique_integer([:positive])
    artist = Repo.insert!(%Artist{name: "Djavan #{n}"})

    album =
      Repo.insert!(%Album{
        title: "Na Pista #{n}",
        mbid: "mbid-#{n}",
        artist_id: artist.id,
        cover_url: "https://coverartarchive.org/release-group/mbid-#{n}/front-500"
      })

    expect(Jukeboxd.DeezerMock, :search_albums, fn _, _ ->
      {:ok, [hit("Na Pista #{n}", "Djavan #{n}", "https://dz/pista.jpg")]}
    end)

    assert redirected_to(get(conn, "/api/covers/mbid-#{n}")) == "https://dz/pista.jpg"
    assert Repo.get!(Album, album.id).cover_url == "https://dz/pista.jpg"

    assert redirected_to(get(conn, "/api/covers/nao-existe")) == "/images/cover-placeholder.svg"
  end
end

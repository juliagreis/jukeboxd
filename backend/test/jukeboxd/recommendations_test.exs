defmodule Jukeboxd.RecommendationsTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.{Accounts, Catalog, Repo}
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Reviews.Rating

  defp user(handle) do
    {:ok, u} =
      Accounts.register_user(%{
        "name" => "Pessoa #{handle}",
        "handle" => handle,
        "email" => "#{handle}@x.dev",
        "password" => "senha1234"
      })

    u
  end

  defp album(title, artist, genre, cover \\ "https://c/x.jpg"),
    do: Repo.insert!(%Album{title: title, artist_id: artist.id, genre: genre, cover_url: cover})

  defp rate(user, album, value),
    do: Repo.insert!(%Rating{user_id: user.id, album_id: album.id, value: value})

  test "parte dos álbuns que a pessoa avaliou bem e diz o motivo" do
    eu = user("rec.eu")
    outra = user("rec.outra")
    mac = Repo.insert!(%Artist{name: "Mac Teste"})
    banda = Repo.insert!(%Artist{name: "Banda Teste"})

    salad = album("Salad Teste", mac, "Indie rock")
    rate(eu, salad, 10)
    mais_mac = album("Outro do Mac", mac, "Indie rock")
    mesmo_genero = album("Mesmo Gênero", banda, "Indie rock")
    da_outra = album("Da Outra Pessoa", banda, "Jazz")
    _sem_capa = album("Sem Capa", mac, "Indie rock", nil)
    rate(outra, salad, 9)
    rate(outra, da_outra, 10)

    recs = Catalog.recommendations(eu.id, 3)
    reasons = Map.new(recs, fn {a, reason} -> {a.title, reason} end)

    assert reasons == %{
             "Da Outra Pessoa" => "Quem curtiu Salad Teste também curtiu",
             "Outro do Mac" => "Mais de Mac Teste",
             "Mesmo Gênero" => "Porque você curtiu Salad Teste"
           }

    refute Enum.any?(recs, fn {a, _} -> a.id in [salad.id] end)
    assert mais_mac.id in Enum.map(recs, fn {a, _} -> a.id end)
    assert mesmo_genero.id in Enum.map(recs, fn {a, _} -> a.id end)
  end

  test "sem notas nem escutas, cai nos populares com capa" do
    eu = user("rec.novo")
    artist = Repo.insert!(%Artist{name: "Popular Teste"})
    album("Popular", artist, nil)

    assert [{%Album{}, "Popular no Jukeboxd"} | _] = Catalog.recommendations(eu.id, 3)
  end
end

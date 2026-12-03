defmodule Jukeboxd.Fixtures do
  @moduledoc "Dados prontos para os testes."

  alias Jukeboxd.{Accounts, Repo}
  alias Jukeboxd.Catalog.{Album, Artist, Track}

  def user_fixture(attrs \\ %{}) do
    n = System.unique_integer([:positive])

    {:ok, user} =
      Accounts.register_user(
        Map.merge(
          %{
            "name" => "Pessoa #{n}",
            "handle" => "pessoa#{n}",
            "email" => "pessoa#{n}@email.com",
            "password" => "senha123"
          },
          attrs
        )
      )

    user
  end

  def artist_fixture(attrs \\ %{}), do: Repo.insert!(struct(%Artist{name: "Artista"}, attrs))

  def album_fixture(attrs \\ %{}) do
    attrs = Map.put_new_lazy(attrs, :artist_id, fn -> artist_fixture().id end)
    Repo.insert!(struct(%Album{title: "Álbum", release_year: 2020, genre: "Folk"}, attrs))
  end

  def track_fixture(album, attrs \\ %{}) do
    Repo.insert!(struct(%Track{title: "Faixa", position: 1, album_id: album.id}, attrs))
  end
end

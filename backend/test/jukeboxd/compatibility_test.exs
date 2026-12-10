defmodule Jukeboxd.CompatibilityTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.{Accounts, Repo, Reviews, Social}
  alias Jukeboxd.Catalog.{Album, Artist}

  defp user!(handle) do
    {:ok, u} =
      Accounts.register_user(%{
        "name" => handle,
        "handle" => handle,
        "email" => "#{handle}@email.com",
        "password" => "senha1234"
      })

    u
  end

  defp albums(n) do
    artist = Repo.insert!(%Artist{name: "Banda"})
    for i <- 1..n, do: Repo.insert!(%Album{title: "Disco #{i}", artist_id: artist.id})
  end

  defp rate_all(user, albums, value),
    do: for(a <- albums, do: {:ok, _} = Reviews.rate_album(user, a.id, value))

  setup do: %{a: user!("a.cmp"), b: user!("b.cmp"), albums: albums(8)}

  test "notas iguais dão 100", %{a: a, b: b, albums: albums} do
    rate_all(a, albums, 4)
    rate_all(b, albums, 4)
    assert %{score: 100, common: 8, shared: shared} = Social.compatibility(a, b)
    assert length(shared) == 6
  end

  test "notas opostas dão 0 e não há capas em comum", %{a: a, b: b, albums: albums} do
    rate_all(a, albums, 0.5)
    rate_all(b, albums, 5)
    assert %{score: 0, shared: []} = Social.compatibility(a, b)
  end

  test "menos de 3 em comum não tem nota", %{a: a, b: b, albums: albums} do
    rate_all(a, Enum.take(albums, 2), 5)
    rate_all(b, Enum.take(albums, 2), 5)
    assert %{score: nil, common: 2} = Social.compatibility(a, b)
  end
end

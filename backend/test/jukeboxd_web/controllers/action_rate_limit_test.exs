defmodule JukeboxdWeb.ActionRateLimitTest do
  # Altera configuração global da aplicação, por isso não roda em paralelo.
  use JukeboxdWeb.ConnCase, async: false

  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.Repo

  import Mox

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    # a busca sem resultado locais consulta o MusicBrainz; aqui devolvemos vazio
    stub(Jukeboxd.MusicBrainzMock, :search_release_groups, fn _query, _opts ->
      {:ok, %{"release-groups" => []}}
    end)

    previous = Application.get_env(:jukeboxd, :action_rate_limit)

    Application.put_env(:jukeboxd, :action_rate_limit,
      write_limit: 2,
      search_limit: 2,
      scale_ms: 60_000
    )

    on_exit(fn -> Application.put_env(:jukeboxd, :action_rate_limit, previous) end)
    :ok
  end

  test "publicação de resenhas é limitada por usuário", %{conn: conn} do
    artist = Repo.insert!(%Artist{name: "Banda Limite"})
    album = Repo.insert!(%Album{title: "Disco Limite", artist_id: artist.id})

    params = %{
      "name" => "Limite Teste",
      "handle" => "limite.teste",
      "email" => "limite@email.com",
      "password" => "senha1234"
    }

    session = post(conn, "/api/auth/register", params)

    statuses =
      for n <- 1..3 do
        session
        |> recycle()
        |> post("/api/albums/#{album.id}/reviews", %{"body" => "Resenha número #{n}"})
        |> Map.fetch!(:status)
      end

    assert Enum.take(statuses, 2) |> Enum.all?(&(&1 != 429))
    assert List.last(statuses) == 429
  end

  test "busca é limitada por IP", %{conn: conn} do
    conn = %{conn | remote_ip: {10, 9, 8, 7}}

    statuses =
      for _ <- 1..3 do
        conn
        |> recycle()
        |> Map.put(:remote_ip, {10, 9, 8, 7})
        |> get("/api/search", %{"q" => "a"})
        |> Map.fetch!(:status)
      end

    assert Enum.take(statuses, 2) |> Enum.all?(&(&1 != 429))
    assert List.last(statuses) == 429
  end
end

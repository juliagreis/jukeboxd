defmodule JukeboxdWeb.UserRatingsTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.{Accounts, Library, Repo, Reviews}
  alias Jukeboxd.Catalog.{Album, Artist}

  setup do
    {:ok, user} =
      Accounts.register_user(%{
        name: "Vitrine User",
        handle: "vitrine_user",
        email: "vitrine@jukeboxd.dev",
        password: "Password123!"
      })

    artist = Repo.insert!(%Artist{name: "Artista Vitrine"})

    rock =
      Repo.insert!(%Album{
        title: "Zebra Rock",
        artist_id: artist.id,
        release_year: 2020,
        genre: "Rock"
      })

    jazz =
      Repo.insert!(%Album{
        title: "Aurora Jazz",
        artist_id: artist.id,
        release_year: 2024,
        genre: "Jazz"
      })

    {:ok, _} = Reviews.rate_album(user, rock.id, 3.5)
    {:ok, _} = Reviews.rate_album(user, jazz.id, 5.0)
    {:ok, _} = Library.add_favorite(user, jazz.id)

    %{user: user, rock: rock, jazz: jazz}
  end

  test "GET /api/users/:handle/ratings lista, ordena e filtra avaliações", %{
    conn: conn,
    user: user,
    rock: rock,
    jazz: jazz
  } do
    res = conn |> get("/api/users/#{user.handle}/ratings?sort=rating_desc") |> json_response(200)
    assert res["total"] == 2
    assert res["genres"] == ["Jazz", "Rock"]
    assert Enum.map(res["data"], & &1["id"]) == [jazz.id, rock.id]
    assert hd(res["data"])["userRating"] == 5.0
    assert hd(res["data"])["favorited"] == true

    asc = conn |> get("/api/users/#{user.handle}/ratings?sort=rating_asc") |> json_response(200)
    assert Enum.map(asc["data"], & &1["id"]) == [rock.id, jazz.id]

    alpha = conn |> get("/api/users/#{user.handle}/ratings?sort=title") |> json_response(200)
    assert Enum.map(alpha["data"], & &1["id"]) == [jazz.id, rock.id]

    filtered =
      conn
      |> get("/api/users/#{user.handle}/ratings?genre=Rock&minRating=3")
      |> json_response(200)

    assert filtered["total"] == 1
    assert Enum.map(filtered["data"], & &1["id"]) == [rock.id]
  end

  test "GET /api/users/:handle/ratings retorna 404 para usuário inexistente", %{conn: conn} do
    assert conn |> get("/api/users/nao_existe_123/ratings") |> json_response(404)
  end

  test "PATCH /api/me atualiza showcaseMode e GET /api/users/:handle retorna destaque", %{
    conn: conn,
    user: user,
    jazz: jazz
  } do
    conn =
      conn
      |> post("/api/auth/login", %{"email" => user.email, "password" => "Password123!"})

    updated =
      conn
      |> patch("/api/me", %{
        "name" => user.name,
        "handle" => user.handle,
        "showcaseMode" => "top_rated"
      })
      |> json_response(200)

    assert updated["data"]["showcaseMode"] == "top_rated"

    profile = conn |> get("/api/users/#{user.handle}") |> json_response(200)
    assert profile["data"]["showcase"]["mode"] == "top_rated"
    assert profile["data"]["showcase"]["label"] == "melhor avaliado"
    assert profile["data"]["showcase"]["album"]["id"] == jazz.id
  end
end

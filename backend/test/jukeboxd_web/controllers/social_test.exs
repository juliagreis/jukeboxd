defmodule JukeboxdWeb.SocialTest do
  use JukeboxdWeb.ConnCase, async: true

  defp signup(handle) do
    params = %{
      "name" => "Pessoa #{handle}",
      "handle" => handle,
      "email" => "#{handle}@email.com",
      "password" => "senha1234"
    }

    Phoenix.ConnTest.build_conn() |> post("/api/auth/register", params)
  end

  test "seguir aparece em seguidores e seguindo e pode ser desfeito" do
    ana = signup("ana.social")
    signup("beto.social")

    assert %{"data" => %{"following" => true}} =
             ana |> recycle() |> put("/api/users/beto.social/follow") |> json_response(200)

    visitor = Phoenix.ConnTest.build_conn()

    assert %{"data" => [%{"handle" => "@ana.social"}]} =
             visitor |> get("/api/users/beto.social/followers") |> json_response(200)

    assert %{"data" => [%{"handle" => "@beto.social"}]} =
             visitor |> get("/api/users/ana.social/following") |> json_response(200)

    assert %{"data" => %{"following" => false}} =
             ana |> recycle() |> delete("/api/users/beto.social/follow") |> json_response(200)

    assert %{"data" => []} =
             visitor |> get("/api/users/beto.social/followers") |> json_response(200)
  end

  test "seguir uma pessoa inexistente devolve 404" do
    ana = signup("ana.social2")
    assert ana |> recycle() |> put("/api/users/ninguem.aqui/follow") |> json_response(404)
  end

  test "visitante não segue ninguém (401)" do
    signup("beto.social2")
    visitor = Phoenix.ConnTest.build_conn()
    assert visitor |> put("/api/users/beto.social2/follow") |> json_response(401)
  end

  test "perfil público de quem não existe devolve 404" do
    assert Phoenix.ConnTest.build_conn() |> get("/api/users/ninguem.aqui") |> json_response(404)
  end

  alias Jukeboxd.{Accounts, Repo, Reviews, Social}
  alias Jukeboxd.Catalog.{Album, Artist}

  defp user!(handle) do
    {:ok, u} =
      Accounts.register_user(%{
        "name" => "Pessoa #{handle}",
        "handle" => handle,
        "email" => "#{handle}@email.com",
        "password" => "senha1234"
      })

    u
  end

  defp album!(title) do
    artist = Repo.insert!(%Artist{name: "Banda #{title}"})
    Repo.insert!(%Album{title: title, artist_id: artist.id})
  end

  defp login(handle),
    do:
      Phoenix.ConnTest.build_conn()
      |> post("/api/auth/login", %{"email" => "#{handle}@email.com", "password" => "senha1234"})

  test "sugestões incluem quem tem zero seguidores, sem você nem quem já segue" do
    ana = user!("ana.sug")
    beto = user!("beto.sug")
    user!("cida.sug")
    {:ok, _} = Social.follow(ana, "beto.sug")
    assert beto.id

    conn = login("ana.sug")

    handles =
      conn
      |> recycle()
      |> get("/api/users/suggestions")
      |> json_response(200)
      |> Map.get("data")
      |> Enum.map(& &1["handle"])

    assert "@cida.sug" in handles
    refute "@ana.sug" in handles
    refute "@beto.sug" in handles
  end

  test "followers e following trazem following do visitante logado" do
    ana = user!("ana.flw")
    user!("beto.flw")
    user!("cida.flw")
    {:ok, _} = Social.follow(ana, "beto.flw")
    {:ok, _} = Social.follow(user!("dani.flw"), "ana.flw")
    {:ok, _} = Social.follow(ana, "dani.flw")

    conn = login("ana.flw")

    assert %{"data" => [%{"handle" => "@dani.flw", "following" => true}]} =
             conn |> recycle() |> get("/api/users/ana.flw/followers") |> json_response(200)

    visitor = Phoenix.ConnTest.build_conn()

    assert %{"data" => [%{"following" => false}]} =
             visitor |> get("/api/users/ana.flw/followers") |> json_response(200)
  end

  test "amigos do álbum: só seguidos com nota, escala 0.5..5, visitante recebe []" do
    ana = user!("ana.alb")
    beto = user!("beto.alb")
    cida = user!("cida.alb")
    user!("dani.alb")
    album = album!("Disco Amigos")
    {:ok, _} = Social.follow(ana, "beto.alb")
    {:ok, _} = Reviews.rate_album(beto, album.id, 4.5)
    {:ok, _} = Reviews.rate_album(cida, album.id, 2)

    conn = login("ana.alb")

    assert %{"data" => [%{"user" => %{"handle" => "@beto.alb"}, "rating" => 4.5}]} =
             conn |> recycle() |> get("/api/albums/#{album.id}/friends") |> json_response(200)

    assert %{"data" => []} =
             Phoenix.ConnTest.build_conn()
             |> get("/api/albums/#{album.id}/friends")
             |> json_response(200)
  end

  test "compatibilidade: requer login, 404 e 403, e devolve score e capas em comum" do
    ana = user!("ana.cmp")
    beto = user!("beto.cmp")
    albums = for n <- 1..3, do: album!("Comum #{n}")
    for al <- albums, do: {:ok, _} = Reviews.rate_album(ana, al.id, 5)
    for al <- albums, do: {:ok, _} = Reviews.rate_album(beto, al.id, 4.5)

    assert Phoenix.ConnTest.build_conn()
           |> get("/api/users/beto.cmp/compatibility")
           |> json_response(401)

    conn = login("ana.cmp")
    assert conn |> recycle() |> get("/api/users/ninguem.cmp/compatibility") |> json_response(404)
    assert conn |> recycle() |> get("/api/users/ana.cmp/compatibility") |> json_response(403)

    assert %{"data" => %{"score" => 89, "common" => 3, "shared" => shared}} =
             conn |> recycle() |> get("/api/users/beto.cmp/compatibility") |> json_response(200)

    assert length(shared) == 3
    assert beto.id
  end

  test "feed completa o metadata a partir do álbum, descarta o irresolvível e traz a resenha" do
    ana = user!("ana.fd")
    beto = user!("beto.fd")
    {:ok, _} = Social.follow(ana, "beto.fd")
    album = album!("Disco Feed")
    {:ok, _} = Reviews.rate_album(beto, album.id, 4)
    {:ok, review} = Reviews.create_review(beto, album.id, %{"body" => "Muito bom"})
    {:ok, _} = Reviews.like_review(ana, review.review.id)

    # atividades antigas: sem metadata, e uma apontando para álbum que não existe
    Social.record(beto, :favorited, :album, album.id, %{})
    Social.record(beto, :rated, :album, Ecto.UUID.generate(), %{})

    conn = login("ana.fd")
    %{"data" => data} = conn |> recycle() |> get("/api/feed") |> json_response(200)

    assert Enum.all?(data, &(&1["metadata"]["title"] == "Disco Feed"))
    assert length(data) == 3

    assert %{"review" => %{"likesCount" => 1, "commentsCount" => 0, "liked" => true}} =
             Enum.find(data, &(&1["verb"] == "reviewed"))
  end

  test "quem curtiu resenha e lista; lista privada só para o dono" do
    ana = user!("ana.lk")
    beto = user!("beto.lk")
    user!("cida.lk")
    album = album!("Disco Likes")
    {:ok, %{review: review}} = Reviews.create_review(ana, album.id, %{"body" => "Ótimo disco"})
    {:ok, _} = Reviews.like_review(beto, review.id)
    {:ok, _} = Social.follow(ana, "beto.lk")

    visitor = Phoenix.ConnTest.build_conn()

    assert %{"data" => [%{"handle" => "@beto.lk", "following" => false}]} =
             visitor |> get("/api/reviews/#{review.id}/likes") |> json_response(200)

    assert %{"data" => [%{"handle" => "@beto.lk", "following" => true}]} =
             login("ana.lk")
             |> recycle()
             |> get("/api/reviews/#{review.id}/likes")
             |> json_response(200)

    assert visitor |> get("/api/reviews/#{Ecto.UUID.generate()}/likes") |> json_response(404)

    {:ok, list} = Jukeboxd.Lists.create(ana, %{"title" => "Privada", "is_public" => false})
    :ok = Jukeboxd.Lists.like(list, beto)

    assert visitor |> get("/api/lists/#{list.id}/likes") |> json_response(404)

    assert login("beto.lk")
           |> recycle()
           |> get("/api/lists/#{list.id}/likes")
           |> json_response(404)

    assert %{"data" => [%{"handle" => "@beto.lk"}]} =
             login("ana.lk")
             |> recycle()
             |> get("/api/lists/#{list.id}/likes")
             |> json_response(200)
  end

  test "busca de álbuns filtra por year e ignora year inválido" do
    artist = Repo.insert!(%Artist{name: "Banda Ano"})
    Repo.insert!(%Album{title: "Disco 1999", artist_id: artist.id, release_year: 1999})
    Repo.insert!(%Album{title: "Disco 2005", artist_id: artist.id, release_year: 2005})
    conn = Phoenix.ConnTest.build_conn()

    titles = fn q ->
      conn
      |> get("/api/search?type=albums&" <> q)
      |> json_response(200)
      |> get_in(["data", "albums"])
      |> Enum.map(& &1["title"])
    end

    assert titles.("year=1999") == ["Disco 1999"]
    assert titles.("year=2005&q=Disco") == ["Disco 2005"]
    assert titles.("year=1999&genre=Inexistente") == []
    assert length(titles.("year=abc")) == 2
  end
end

defmodule JukeboxdWeb.NotificationsTest do
  use JukeboxdWeb.ConnCase, async: true
  alias Jukeboxd.Catalog.{Album, Artist}
  alias Jukeboxd.{Accounts, Repo, Reviews}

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

  defp login(handle),
    do:
      Phoenix.ConnTest.build_conn()
      |> post("/api/auth/login", %{"email" => "#{handle}@email.com", "password" => "senha1234"})

  defp review!(user, title) do
    artist = Repo.insert!(%Artist{name: "Banda #{title}"})
    album = Repo.insert!(%Album{title: title, artist_id: artist.id})
    {:ok, %{review: r}} = Reviews.create_review(user, album.id, %{"body" => "Muito bom"})
    {album, r}
  end

  defp notifications(handle) do
    login(handle) |> recycle() |> get("/api/notifications") |> json_response(200)
  end

  test "follow, curtida e comentário geram as 3 notificações com ator e resenha" do
    ana = user!("ana.nt")
    user!("beto.nt")
    {album, review} = review!(ana, "Disco NT")
    beto = login("beto.nt")

    beto |> recycle() |> put("/api/users/ana.nt/follow") |> json_response(200)
    beto |> recycle() |> put("/api/reviews/#{review.id}/like") |> json_response(200)

    beto
    |> recycle()
    |> post("/api/reviews/#{review.id}/comments", %{"body" => "Concordo"})
    |> json_response(201)

    assert %{"unreadCount" => 3, "data" => data} = notifications("ana.nt")
    assert Enum.map(data, & &1["type"]) |> Enum.sort() == ~w(follow review_comment review_like)
    assert Enum.all?(data, &(&1["actor"]["handle"] == "@beto.nt" and &1["read"] == false))

    assert %{"review" => %{"albumId" => album_id, "albumTitle" => "Disco NT"}} =
             Enum.find(data, &(&1["type"] == "review_like"))

    assert album_id == album.id
    assert Enum.find(data, &(&1["type"] == "follow"))["review"] == nil
  end

  test "ações em si mesmo não notificam" do
    ana = user!("ana.self")
    {_, review} = review!(ana, "Disco Self")
    conn = login("ana.self")

    conn |> recycle() |> put("/api/reviews/#{review.id}/like") |> json_response(200)

    conn
    |> recycle()
    |> post("/api/reviews/#{review.id}/comments", %{"body" => "eu"})
    |> json_response(201)

    conn |> recycle() |> put("/api/users/ana.self/follow") |> json_response(403)

    assert %{"data" => [], "unreadCount" => 0} = notifications("ana.self")
  end

  test "recurtir e seguir de novo não duplicam" do
    ana = user!("ana.dup")
    user!("beto.dup")
    {_, review} = review!(ana, "Disco Dup")
    beto = login("beto.dup")

    for _ <- 1..2 do
      beto |> recycle() |> put("/api/reviews/#{review.id}/like") |> json_response(200)
      beto |> recycle() |> put("/api/users/ana.dup/follow") |> json_response(200)
    end

    beto |> recycle() |> delete("/api/reviews/#{review.id}/like") |> json_response(200)
    beto |> recycle() |> put("/api/reviews/#{review.id}/like") |> json_response(200)

    assert %{"unreadCount" => 2, "data" => [_, _]} = notifications("ana.dup")
  end

  test "visitante recebe 401" do
    visitor = Phoenix.ConnTest.build_conn()
    assert visitor |> get("/api/notifications") |> json_response(401)
    assert visitor |> post("/api/notifications/read") |> json_response(401)
  end

  test "cada pessoa vê só as suas e marcar lidas não mexe nas dos outros" do
    ana = user!("ana.iso")
    beto = user!("beto.iso")
    user!("cida.iso")
    {_, ana_review} = review!(ana, "Disco Iso A")
    {_, beto_review} = review!(beto, "Disco Iso B")
    cida = login("cida.iso")

    cida |> recycle() |> put("/api/reviews/#{ana_review.id}/like") |> json_response(200)
    cida |> recycle() |> put("/api/reviews/#{beto_review.id}/like") |> json_response(200)

    assert %{"data" => [%{"review" => %{"albumTitle" => "Disco Iso A"}}]} =
             notifications("ana.iso")

    assert %{"data" => [%{"review" => %{"albumTitle" => "Disco Iso B"}}]} =
             notifications("beto.iso")

    assert %{"data" => []} = notifications("cida.iso")

    ana_conn = login("ana.iso")

    assert %{"data" => %{"unreadCount" => 0}} =
             ana_conn |> recycle() |> post("/api/notifications/read") |> json_response(200)

    assert %{"unreadCount" => 0, "data" => [%{"read" => true}]} = notifications("ana.iso")
    assert %{"unreadCount" => 1, "data" => [%{"read" => false}]} = notifications("beto.iso")
  end
end

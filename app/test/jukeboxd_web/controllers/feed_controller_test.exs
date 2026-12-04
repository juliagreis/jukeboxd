defmodule JukeboxdWeb.FeedControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.{Library, Reviews, Social}

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, user: user, conn: log_in(conn, user)}
  end

  test "sem ninguém seguido mostra o estado vazio", %{conn: conn} do
    html = conn |> get(~p"/feed") |> html_response(200)
    assert html =~ "Nada por aqui ainda"
    assert html =~ ~s(aria-current="page")
  end

  test "mostra resenhas e escutas de quem segue, sem anotação nem e-mail", %{
    conn: conn,
    user: user
  } do
    amiga = user_fixture(%{"name" => "Amiga Bia"})
    outra = user_fixture(%{"name" => "Desconhecida"})
    album = album_fixture(%{title: "Disco Feed"})
    {:ok, _} = Social.follow(user, amiga.handle)
    {:ok, _} = Library.log_entry(amiga, album.id, %{"note" => "anotacao-privada"})
    {:ok, _} = Reviews.create_review(amiga, album.id, %{"body" => "<b>x</b>", "rating" => 4})
    {:ok, _} = Library.log_entry(outra, album.id, %{})

    html = conn |> get(~p"/feed") |> html_response(200)
    assert html =~ "Amiga Bia"
    assert html =~ "escreveu uma resenha de"
    assert html =~ "escutou"
    assert html =~ "Disco Feed"
    assert html =~ "&lt;b&gt;x&lt;/b&gt;"
    refute html =~ "anotacao-privada"
    refute html =~ "Desconhecida"
    refute html =~ amiga.email
  end
end

defmodule JukeboxdWeb.AlbumControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.Reviews

  test "mostra capa, faixas, resenhas e álbuns relacionados", %{conn: conn} do
    artist = artist_fixture(%{name: "Cobre"})
    album = album_fixture(%{title: "Principal", artist_id: artist.id})
    album_fixture(%{title: "Outro do Artista", artist_id: artist.id})
    track_fixture(album, %{title: "Primeira", length_seconds: 241})
    user = user_fixture()
    {:ok, _} = Reviews.create_review(user, album.id, %{"body" => "<b>ótimo</b>", "rating" => 4.5})

    html = conn |> get(~p"/albums/#{album.id}") |> html_response(200)
    assert html =~ "Principal"
    assert html =~ "Primeira"
    assert html =~ "4:01"
    assert html =~ "Outro do Artista"
    assert html =~ "&lt;b&gt;ótimo&lt;/b&gt;"
    assert html =~ "4,5 de 5 estrelas"
    assert html =~ ~s(referrerpolicy="no-referrer")
    refute html =~ user.email
    refute html =~ "Curtir"
  end

  test "álbum sem faixas nem resenhas mostra os estados vazios", %{conn: conn} do
    album = album_fixture()
    html = conn |> get(~p"/albums/#{album.id}") |> html_response(200)
    assert html =~ "ainda não foram cadastradas"
    assert html =~ "Ainda não há resenhas"
    assert html =~ "–"
  end

  test "id malformado ou inexistente dá 404", %{conn: conn} do
    assert conn |> get("/albums/abc") |> html_response(404) =~ "Página não encontrada"
    assert conn |> get(~p"/albums/#{Ecto.UUID.generate()}") |> html_response(404)
    assert conn |> get("/albums/%00") |> html_response(404)
  end
end

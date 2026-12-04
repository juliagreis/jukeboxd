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

  test "visitante vê Entre para avaliar e nenhum formulário de escrita", %{conn: conn} do
    album = album_fixture()
    html = conn |> get(~p"/albums/#{album.id}") |> html_response(200)
    assert html =~ "Entre para avaliar"
    assert html =~ ~s(href="/login")
    refute html =~ "Salvar nota"
    refute html =~ "Registrar escuta"
    refute html =~ "_csrf_token"
  end

  test "quem está logado vê nota, favorito e diário", %{conn: conn} do
    album = album_fixture()
    user = user_fixture()
    html = conn |> log_in(user) |> get(~p"/albums/#{album.id}") |> html_response(200)
    assert html =~ "Salvar nota"
    refute html =~ "Remover nota"
    assert html =~ "Favoritar"
    assert html =~ "Registrar escuta"
    assert html =~ "Escrever resenha"
    refute html =~ "Entre para avaliar"
    assert html =~ ~s(name="_csrf_token")
    assert length(Regex.scan(~r/type="radio"/, html)) == 10
  end

  test "mostra a nota atual, o favorito e os botões da própria resenha", %{conn: conn} do
    album = album_fixture()
    user = user_fixture()

    {:ok, _} =
      Reviews.create_review(user, album.id, %{"body" => "Minha opinião", "rating" => 3.5})

    {:ok, _} = Jukeboxd.Library.add_favorite(user, album.id)

    html = conn |> log_in(user) |> get(~p"/albums/#{album.id}") |> html_response(200)
    assert html =~ ~r/value="3\.5"[^>]*checked/
    assert html =~ "Remover nota"
    assert html =~ "Remover dos favoritos"
    assert html =~ "Editar"
    assert html =~ "Apagar"
    refute html =~ "Escrever resenha"

    # a resenha de outra pessoa não ganha botões
    other = user_fixture()
    html = conn |> log_in(other) |> get(~p"/albums/#{album.id}") |> html_response(200)
    refute html =~ "Apagar"
  end

  test "só quem entrou vê o formulário de adicionar à lista, com as próprias listas", %{
    conn: conn
  } do
    album = album_fixture()
    user = user_fixture()
    {:ok, minha} = Jukeboxd.Lists.create_list(user, %{"title" => "Minha <i>lista</i>"})
    {:ok, _} = Jukeboxd.Lists.create_list(user_fixture(), %{"title" => "De outra pessoa"})

    html = conn |> log_in(user) |> get(~p"/albums/#{album.id}") |> html_response(200)
    assert html =~ ~s(action="/albums/#{album.id}/list-items")
    assert html =~ ~s(name="list_id")
    assert html =~ ~s(<option value="#{minha.id}">Minha &lt;i&gt;lista&lt;/i&gt;</option>)
    refute html =~ "De outra pessoa"

    visitante = conn |> get(~p"/albums/#{album.id}") |> html_response(200)
    refute visitante =~ "list-items"
  end

  test "sem listas, o álbum oferece criar uma", %{conn: conn} do
    album = album_fixture()
    html = conn |> log_in(user_fixture()) |> get(~p"/albums/#{album.id}") |> html_response(200)
    assert html =~ "Você ainda não tem listas."
    assert html =~ ~s(href="/lists/new")
    refute html =~ "list-items"
  end
end

defmodule JukeboxdWeb.StatsControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  alias Jukeboxd.{Library, Reviews}

  setup %{conn: conn} do
    user = user_fixture()
    {:ok, user: user, conn: log_in(conn, user), year: Library.today().year}
  end

  test "visitante vai ao login", %{conn: _} do
    assert redirected_to(get(build_conn(), ~p"/stats")) == ~p"/login"
  end

  test "ano sem dados mostra a página com aviso", %{conn: conn, year: y} do
    html = conn |> get(~p"/stats") |> html_response(200)
    assert html =~ "Seu ano em música"
    assert html =~ "Nenhuma escuta registrada em #{y}"
    assert html =~ ~s(aria-current="true")
    assert html =~ "Sem escutas com gênero"
    refute html =~ "Exportar"
  end

  test "mostra números, destaques e escapa o texto", %{conn: conn, user: user, year: y} do
    artista = artist_fixture(%{name: "<i>Ana</i>"})
    album = album_fixture(%{title: "<script>x</script>", artist_id: artista.id})
    {:ok, _} = Library.log_entry(user, album.id, %{"listened_on" => "#{y}-02-10"})
    {:ok, _} = Reviews.rate_album(user, album.id, 4.5)

    html = conn |> get(~p"/stats?#{[year: y]}") |> html_response(200)
    assert html =~ "&lt;script&gt;x&lt;/script&gt;"
    assert html =~ "&lt;i&gt;Ana&lt;/i&gt;"
    refute html =~ "<script>x"
    assert html =~ "4,5"
    assert html =~ "Fev: 1 escuta"
    refute html =~ user.email
  end

  test "ano inválido ou fora do intervalo vira o ano atual", %{conn: conn, year: y} do
    for query <- [
          "?year=abc",
          "?year=99999",
          "?year=",
          "?year=1899",
          "?year=%00",
          "?year[]=2024",
          "?year[a]=b",
          "?year=2024%00"
        ] do
      html = conn |> get("/stats" <> query) |> html_response(200)
      assert html =~ ~r/aria-current="true"[^>]*>\s*#{y}\s*</
    end
  end

  test "ano pedido fica marcado e os anos viram links", %{conn: conn, user: user, year: y} do
    {:ok, _} = Library.log_entry(user, album_fixture().id, %{"listened_on" => "#{y - 1}-05-05"})
    html = conn |> get("/stats?year=#{y - 1}") |> html_response(200)
    assert html =~ ~r/aria-current="true"[^>]*>\s*#{y - 1}\s*</
    assert html =~ ~s(href="/stats?year=#{y}")
    assert html =~ "1 escuta"
  end

  test "dados de outra pessoa não aparecem", %{conn: conn, year: y} do
    {:ok, _} =
      Library.log_entry(user_fixture(), album_fixture(%{title: "Alheio"}).id, %{
        "listened_on" => "#{y}-01-01"
      })

    refute conn |> get(~p"/stats") |> html_response(200) =~ "Alheio"
  end

  test "menu e rodapé mostram Estatísticas só para quem entrou", %{conn: conn} do
    assert conn |> get(~p"/stats") |> html_response(200) =~ ~s(href="/stats")
    refute build_conn() |> get(~p"/") |> html_response(200) =~ "Estatísticas"
  end
end

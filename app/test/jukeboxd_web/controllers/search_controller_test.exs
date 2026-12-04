defmodule JukeboxdWeb.SearchControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  setup do
    artist = artist_fixture(%{name: "Rio Marrom"})
    a = album_fixture(%{title: "Cem % Puro", artist_id: artist.id, genre: "Folk"})
    b = album_fixture(%{title: "Sinais", artist_id: artist.id, genre: "Rock"})
    track_fixture(a, %{title: "Faixa Um"})
    {:ok, a: a, b: b}
  end

  test "sem termo lista os álbuns e os filtros", %{conn: conn} do
    html = conn |> get(~p"/search") |> html_response(200)
    assert html =~ "Cem % Puro"
    assert html =~ "Sinais"
    assert html =~ "Gênero"
    assert html =~ "Ordenar por"
  end

  test "% e _ valem como texto, não como curinga", %{conn: conn} do
    html = conn |> get(~p"/search?#{[q: "%"]}") |> html_response(200)
    assert html =~ "Cem % Puro"
    refute html =~ "Sinais"

    html = conn |> get(~p"/search?#{[q: "_"]}") |> html_response(200)
    assert html =~ "Nenhum resultado em álbuns"
  end

  test "caractere nulo e parâmetros que não são texto não quebram", %{conn: conn} do
    assert conn |> get("/search?q=%00") |> html_response(200)
    assert conn |> get("/search?q[a]=1&tab[]=x&sort[]=y&genre[a]=b") |> html_response(200)
  end

  test "aba e ordem desconhecidas caem na primeira", %{conn: conn} do
    html = conn |> get(~p"/search?#{[tab: "zzz", sort: "zzz"]}") |> html_response(200)
    assert html =~ ~s(aria-current="page")
    assert html =~ "Cem % Puro"
  end

  test "filtra por gênero e os links mantêm os outros parâmetros", %{conn: conn} do
    html = conn |> get(~p"/search?#{[q: "o", genre: "Folk"]}") |> html_response(200)
    assert html =~ "Cem % Puro"
    refute html =~ "Sinais</div>"
    assert html =~ "tab=songs"
    assert html =~ "genre=Folk"
  end

  test "abas de músicas, artistas, usuários e listas", %{conn: conn} do
    user_fixture(%{"name" => "Ana Lima", "handle" => "analima"})

    assert conn |> get(~p"/search?#{[tab: "songs", q: "faixa"]}") |> html_response(200) =~
             "Faixa Um"

    assert conn |> get(~p"/search?#{[tab: "artists", q: "rio"]}") |> html_response(200) =~
             "2 álbuns no catálogo"

    html = conn |> get(~p"/search?#{[tab: "users", q: "analima"]}") |> html_response(200)
    assert html =~ "Ana Lima"
    refute html =~ "@email.com"

    assert conn |> get(~p"/search?#{[tab: "lists"]}") |> html_response(200) =~
             "Nenhum resultado em listas"
  end

  test "gênero e ordem só aparecem na aba de álbuns", %{conn: conn} do
    html = conn |> get(~p"/search?#{[tab: "songs"]}") |> html_response(200)
    refute html =~ "Ordenar por"
  end
end

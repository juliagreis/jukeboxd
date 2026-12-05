defmodule JukeboxdWeb.PageControllerTest do
  use JukeboxdWeb.ConnCase, async: true

  test "GET / redireciona para /index.html", %{conn: conn} do
    conn = get(conn, "/")
    assert redirected_to(conn) == "/index.html"
  end
end

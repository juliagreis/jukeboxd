defmodule JukeboxdWeb.ErrorHTMLTest do
  use JukeboxdWeb.ConnCase, async: true

  import Phoenix.Template, only: [render_to_string: 4]

  alias JukeboxdWeb.FallbackController

  test "cada página tem seu texto, mesmo sem pipeline" do
    for {template, text} <- [
          {"403", "Acesso negado"},
          {"404", "Página não encontrada"},
          {"500", "Algo deu errado"},
          {"400", "Não deu certo"}
        ] do
      html = render_to_string(JukeboxdWeb.ErrorHTML, template, "html", [])
      assert html =~ text
      assert html =~ "site-header"
    end
  end

  test "rota inexistente responde 404 com a página completa", %{conn: conn} do
    body = conn |> get("/nao-existe") |> html_response(404)
    assert body =~ ~s(<html lang="pt-BR">)
    assert body =~ "/assets/css/app.css"
    assert body =~ "Página não encontrada"
  end

  test "fallback transforma erros dos contextos em 404 e 403", %{conn: conn} do
    conn = conn |> get(~p"/") |> recycle() |> Phoenix.Controller.put_format("html")

    for {reason, status, text} <- [
          {:not_found, 404, "Página não encontrada"},
          {:forbidden, 403, "Acesso negado"}
        ] do
      assert conn
             |> FallbackController.call({:error, reason})
             |> html_response(status) =~ text
    end
  end
end

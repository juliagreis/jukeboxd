defmodule JukeboxdWeb.PageController do
  use JukeboxdWeb, :controller

  @doc "GET / — redireciona para a página inicial estática."
  def home(conn, _params), do: redirect(conn, to: "/index.html")
end

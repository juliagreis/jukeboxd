defmodule JukeboxdWeb.PageController do
  use JukeboxdWeb, :controller

  def home(conn, _params), do: render(conn, :home)
end

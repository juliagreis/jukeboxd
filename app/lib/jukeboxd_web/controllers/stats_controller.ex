defmodule JukeboxdWeb.StatsController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Stats

  def index(conn, params) do
    user = conn.assigns.current_user
    year = Stats.parse_year(params["year"])
    years = Enum.uniq([year | Stats.available_years(user.id)]) |> Enum.sort(:desc)

    render(conn, :index,
      page_title: "Estatísticas",
      year: year,
      years: years,
      stats: Stats.for_year(user.id, year)
    )
  end
end

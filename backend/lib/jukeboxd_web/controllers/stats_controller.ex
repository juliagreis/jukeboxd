defmodule JukeboxdWeb.StatsController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Library

  def show(conn, params) do
    year = parse_year(params["year"], Date.utc_today().year)
    json(conn, %{data: Library.stats(conn.assigns.current_user.id, year)})
  end

  def years(conn, _params) do
    json(conn, %{data: Library.stats_years(conn.assigns.current_user.id)})
  end

  defp parse_year(value, default) when is_integer(value), do: bounded_year(value, default)

  defp parse_year(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {year, ""} -> bounded_year(year, default)
      _ -> default
    end
  end

  defp parse_year(_value, default), do: default

  # `Library.stats/2` consulta até 1º de janeiro de `year + 1`; 9999 + 1 não é uma data válida.
  defp bounded_year(year, _default) when year >= 1900 and year <= 9998, do: year
  defp bounded_year(_year, default), do: default
end

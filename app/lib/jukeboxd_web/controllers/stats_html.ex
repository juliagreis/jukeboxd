defmodule JukeboxdWeb.StatsHTML do
  use JukeboxdWeb, :html

  embed_templates "stats_html/*"

  # altura da barra em %, em relação ao mês com mais escutas
  defp bar_height(value, months) do
    max = months |> Enum.map(&elem(&1, 1)) |> Enum.max()
    if max == 0, do: 0, else: round(value * 100 / max)
  end
end

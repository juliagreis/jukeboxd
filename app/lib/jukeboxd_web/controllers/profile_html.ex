defmodule JukeboxdWeb.ProfileHTML do
  use JukeboxdWeb, :html

  embed_templates "profile_html/*"

  @tabs [
    {"diary", "Diário"},
    {"reviews", "Resenhas"},
    {"favorites", "Favoritos"},
    {"lists", "Listas"}
  ]

  def tabs, do: @tabs
end

defmodule JukeboxdWeb.SearchHTML do
  use JukeboxdWeb, :html

  embed_templates "search_html/*"

  @tabs [
    {"albums", "Álbuns"},
    {"songs", "Músicas"},
    {"artists", "Artistas"},
    {"users", "Usuários"},
    {"lists", "Listas"}
  ]
  @sorts [{"relevance", "Relevância"}, {"rating", "Melhor avaliados"}, {"year", "Mais recentes"}]

  def tabs, do: @tabs
  def sorts, do: @sorts

  @doc "Endereço da busca com os parâmetros atuais, trocando só os de `changes`."
  def search_path(assigns, changes) do
    params = Map.merge(Map.take(assigns, [:q, :tab, :genre, :sort]), Map.new(changes))
    query = for {key, value} <- params, value != "", do: {key, value}
    ~p"/search?#{query}"
  end

  def tab_label(tab), do: @tabs |> List.keyfind(tab, 0) |> elem(1) |> String.downcase()

  def meta(parts), do: parts |> Enum.reject(&is_nil/1) |> Enum.join(" · ")
end

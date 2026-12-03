defmodule JukeboxdWeb.ErrorHTML do
  @moduledoc "Páginas de erro. Veja `render_errors` em config/config.exs."
  use JukeboxdWeb, :html

  embed_templates "error_html/*"

  # demais erros, como 400
  def render(_template, assigns) do
    ~H"""
    <.error_page assigns={assigns} title="Não deu certo">
      Não foi possível concluir o pedido.
    </.error_page>
    """
  end

  attr :assigns, :map, required: true
  attr :title, :string, required: true
  slot :inner_block, required: true

  # rota inexistente não passa pelo pipeline, então flash e current_user podem faltar
  defp error_page(assigns) do
    ~H"""
    <Layouts.app flash={@assigns[:flash] || %{}} current_user={@assigns[:current_user]}>
      <div class="container error-page">
        <h1>{@title}</h1>
        <p>{render_slot(@inner_block)}</p>
        <a class="btn btn--primary" href={~p"/"}>Voltar ao início</a>
      </div>
    </Layouts.app>
    """
  end
end

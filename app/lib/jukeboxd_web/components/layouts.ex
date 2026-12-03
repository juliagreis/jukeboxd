defmodule JukeboxdWeb.Layouts do
  @moduledoc "Moldura das páginas: cabeçalho, avisos e rodapé."
  use JukeboxdWeb, :html

  embed_templates "layouts/*"

  attr :flash, :map, required: true
  attr :current_user, :any, default: nil
  attr :active, :atom, default: nil, doc: "item do menu marcado como página atual"
  attr :chrome, :boolean, default: true, doc: "false nas telas de login e cadastro"
  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <a class="skip-link" href="#main">Pular para o conteúdo</a>

    <header :if={@chrome} class="site-header">
      <div class="container nav">
        <a class="nav__brand" href={~p"/"}><span class="vinyl"></span> Jukeboxd</a>
        <button class="nav__toggle" type="button" aria-label="Abrir menu" aria-expanded="false">
          <svg width="18" height="14" viewBox="0 0 18 14" fill="none" aria-hidden="true">
            <path d="M0 1h18M0 7h18M0 13h18" stroke="currentColor" stroke-width="1.5" />
          </svg>
        </button>
        <nav class="nav__links" aria-label="Navegação principal">
          <a
            href={~p"/"}
            class={@active == :home && "is-active"}
            aria-current={@active == :home && "page"}
          >
            Início
          </a>
        </nav>
        <div class="nav__actions">
          <%= if @current_user do %>
            <span class="nav__avatar" title={@current_user.name}>
              {String.first(@current_user.name)}
            </span>
            <.form for={%{}} action={~p"/logout"} method="delete">
              <button class="btn btn--ghost btn--sm" type="submit">Sair</button>
            </.form>
          <% else %>
            <a class="btn btn--ghost btn--sm" href={~p"/login"}>Entrar</a>
          <% end %>
        </div>
      </div>
    </header>

    <main id="main" class={!@chrome && "auth"}>
      {render_slot(@inner_block)}
    </main>

    <footer :if={@chrome} class="site-footer">
      <div class="container">
        <span>© 2026 Jukeboxd.</span>
        <nav aria-label="Links do rodapé">
          <a href={~p"/"}>Início</a>
          <a :if={!@current_user} href={~p"/login"}>Entrar</a>
        </nav>
      </div>
    </footer>

    <div :if={msg = @flash["info"]} class="toast is-visible" role="status">{msg}</div>
    <div :if={msg = @flash["error"]} class="toast toast--error is-visible" role="alert">{msg}</div>
    """
  end
end

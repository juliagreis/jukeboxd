defmodule JukeboxdWeb.Layouts do
  @moduledoc "Moldura das páginas: cabeçalho, avisos e rodapé."
  use JukeboxdWeb, :html

  embed_templates "layouts/*"

  attr :href, :string, required: true
  attr :active, :boolean, default: false
  slot :inner_block, required: true

  defp nav_link(assigns) do
    ~H"""
    <a href={@href} class={@active && "is-active"} aria-current={@active && "page"}>
      {render_slot(@inner_block)}
    </a>
    """
  end

  attr :flash, :map, required: true
  attr :current_user, :any, default: nil

  attr :active, :atom,
    default: nil,
    doc: "item do menu marcado como página atual (:home, :feed, :search, :lists, :stats)"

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
          <.nav_link href={~p"/"} active={@active == :home}>Início</.nav_link>
          <.nav_link :if={@current_user} href={~p"/feed"} active={@active == :feed}>
            Feed
          </.nav_link>
          <.nav_link href={~p"/search"} active={@active == :search}>Buscar</.nav_link>
          <.nav_link href={~p"/lists"} active={@active == :lists}>Listas</.nav_link>
          <.nav_link :if={@current_user} href={~p"/stats"} active={@active == :stats}>
            Estatísticas
          </.nav_link>
        </nav>
        <form class="nav__search" role="search" action={~p"/search"} method="get">
          <svg width="15" height="15" viewBox="0 0 15 15" fill="none" aria-hidden="true">
            <circle cx="6.5" cy="6.5" r="5.5" stroke="currentColor" />
            <path d="M11 11l3 3" stroke="currentColor" stroke-linecap="round" />
          </svg>
          <input
            type="search"
            name="q"
            placeholder="Buscar músicas, álbuns, artistas…"
            aria-label="Buscar"
          />
        </form>
        <div class="nav__actions">
          <%= if @current_user do %>
            <a
              class="nav__avatar"
              href={~p"/@#{@current_user.handle}"}
              aria-label="Meu perfil"
              title={@current_user.name}
            >
              {String.first(@current_user.name)}
            </a>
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
          <a :if={@current_user} href={~p"/feed"}>Feed</a>
          <a href={~p"/search"}>Buscar</a>
          <a href={~p"/lists"}>Listas</a>
          <a :if={@current_user} href={~p"/stats"}>Estatísticas</a>
          <a :if={!@current_user} href={~p"/login"}>Entrar</a>
        </nav>
      </div>
    </footer>

    <div :if={msg = @flash["info"]} class="toast is-visible" role="status">{msg}</div>
    <div :if={msg = @flash["error"]} class="toast toast--error is-visible" role="alert">{msg}</div>
    """
  end
end

defmodule JukeboxdWeb.JukeboxdComponents do
  @moduledoc "Componentes e formatos próprios do Jukeboxd."
  use Phoenix.Component
  use JukeboxdWeb, :verified_routes

  @doc "Duração da faixa: 241 vira \"4:01\"."
  def format_duration(nil), do: "–"

  def format_duration(seconds) do
    "#{div(seconds, 60)}:#{String.pad_leading("#{rem(seconds, 60)}", 2, "0")}"
  end

  @doc "Nota com uma casa e vírgula: 4.5 vira \"4,5\"."
  def format_rating(value) do
    (value * 1.0) |> :erlang.float_to_binary(decimals: 1) |> String.replace(".", ",")
  end

  @doc "Singular ou plural: plural(2, \"álbum\", \"álbuns\") vira \"2 álbuns\"."
  def plural(n, one, many), do: "#{n} #{if n == 1, do: one, else: many}"

  @doc "Data no formato 31/12/2026 (aceita Date e DateTime)."
  def format_date(date), do: Calendar.strftime(date, "%d/%m/%Y")

  # imagens padrão para quem não tem foto ou capa
  def avatar_url(user),
    do: user.avatar_url || "https://picsum.photos/seed/#{user.handle}/200/200"

  def cover_url(album),
    do: album.cover_url || "https://picsum.photos/seed/album-#{album.id}/500/500"

  def artist_image_url(artist),
    do: artist.image_url || "https://picsum.photos/seed/artist-#{artist.id}/300/300"

  @doc "Cinco estrelas, com preenchimento parcial (4.5 pinta quatro e meia)."
  attr :value, :any, required: true

  def stars(assigns) do
    ~H"""
    <span class="stars" aria-label={"#{format_rating(@value)} de 5 estrelas"}>
      <svg :for={i <- 0..4} viewBox="0 0 20 20" aria-hidden="true">
        <path
          d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z"
          fill="none"
          stroke="currentColor"
          stroke-width="1"
          opacity=".35"
        />
        <%!-- o svg interno recorta a estrela cheia na largura da nota --%>
        <svg x="0" y="0" width={fill(@value, i)} height="20">
          <path
            d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z"
            fill="currentColor"
          />
        </svg>
      </svg>
    </span>
    """
  end

  # largura (0 a 20) da parte pintada da estrela de posição i
  defp fill(value, i), do: max(0, min(1, value - i)) * 20

  @doc "Capa com título e artista (o álbum vem com o artista carregado)."
  attr :album, :map, required: true

  def album_tile(assigns) do
    ~H"""
    <a class="album-tile" href={~p"/albums/#{@album.id}"}>
      <div class="cover">
        <img
          src={cover_url(@album)}
          alt={"Capa do álbum #{@album.title}"}
          loading="lazy"
          referrerpolicy="no-referrer"
        />
      </div>
      <div class="album-tile__title">{@album.title}</div>
      <div class="album-tile__artist">{@album.artist.name}</div>
    </a>
    """
  end

  @doc "Resenha no formato `%{review, user, album, artist, rating}`; a nota pode ser nil."
  attr :item, :map, required: true
  attr :show_album, :boolean, default: false

  def review(assigns) do
    ~H"""
    <article class="review">
      <div class="review__avatar">
        <a href={~p"/@#{@item.user.handle}"}>
          <img src={avatar_url(@item.user)} alt={@item.user.name} referrerpolicy="no-referrer" />
        </a>
      </div>
      <div>
        <div class="review__head">
          <a href={~p"/@#{@item.user.handle}"}><strong>{@item.user.name}</strong></a>
          <.stars :if={@item.rating} value={@item.rating} />
          <time datetime={Date.to_iso8601(DateTime.to_date(@item.review.inserted_at))}>
            {format_date(@item.review.inserted_at)}
          </time>
        </div>
        <p :if={@show_album} class="review__album">
          em <a href={~p"/albums/#{@item.album.id}"}>{@item.album.title}</a> · {@item.artist.name}
        </p>
        <p class="review__body">{@item.review.body}</p>
      </div>
    </article>
    """
  end

  @doc "Cartão de lista com até quatro capas (a lista vem com dono e itens carregados)."
  attr :list, :map, required: true
  attr :show_author, :boolean, default: true

  def list_card(assigns) do
    assigns = assign(assigns, :albums, assigns.list.items |> Enum.take(4) |> Enum.map(& &1.album))

    ~H"""
    <a class="card list-card" href={~p"/lists/#{@list.id}"}>
      <div class="list-card__covers">
        <img
          :for={album <- @albums}
          src={cover_url(album)}
          alt=""
          referrerpolicy="no-referrer"
        />
      </div>
      <div class="list-card__title">{@list.title}</div>
      <div class="list-card__meta">
        <span :if={@show_author}>por {@list.user.name}</span>
        <span>{plural(length(@list.items), "álbum", "álbuns")}</span>
      </div>
    </a>
    """
  end
end

defmodule JukeboxdWeb.SpotifyController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.Spotify
  alias JukeboxdWeb.Serializers

  @doc "GET /api/spotify/connect: guarda um `state` na sessão e manda o navegador ao Spotify."
  def connect(conn, _params) do
    if Spotify.available?() do
      state = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)

      conn
      |> put_session(:spotify_state, state)
      |> redirect(external: Spotify.authorize_url(state, redirect_uri(conn)))
    else
      redirect(conn, to: "/profile.html?spotify=erro")
    end
  end

  @doc "GET /api/spotify/callback: confere o `state`, troca o `code` por tokens e grava a conexão."
  def callback(conn, params) do
    expected = get_session(conn, :spotify_state)
    conn = delete_session(conn, :spotify_state)

    with %{} = user <- conn.assigns.current_user,
         true <- Spotify.available?(),
         state when is_binary(state) and is_binary(expected) <- params["state"],
         true <- Plug.Crypto.secure_compare(state, expected),
         code when is_binary(code) <- params["code"],
         {:ok, _} <- Spotify.connect(user.id, code, redirect_uri(conn)) do
      redirect(conn, to: "/profile.html?spotify=conectado")
    else
      _ -> redirect(conn, to: "/profile.html?spotify=erro")
    end
  end

  def status(conn, _params) do
    connection = if Spotify.available?(), do: Spotify.get_connection(conn.assigns.current_user.id)

    json(conn, %{
      available: Spotify.available?(),
      connected: connection != nil,
      displayName: connection && connection.display_name
    })
  end

  def delete(conn, _params) do
    Spotify.disconnect(conn.assigns.current_user.id)
    send_resp(conn, :no_content, "")
  end

  def suggestions(conn, _params) do
    case Spotify.available?() && Spotify.suggestions(conn.assigns.current_user.id) do
      {:ok, %{to_rate: to_rate, from_top_artists: from_top}} ->
        json(conn, %{
          toRate: Enum.map(to_rate, &serialize/1),
          fromTopArtists: Enum.map(from_top, &Serializers.album/1)
        })

      {:error, :not_connected} ->
        conn |> put_status(:not_found) |> json(%{error: "Spotify não conectado."})

      false ->
        conn |> put_status(:not_found) |> json(%{error: "Spotify não configurado."})

      {:error, _} ->
        conn |> put_status(:bad_gateway) |> json(%{error: "Spotify indisponível agora."})
    end
  end

  def recent(conn, _params) do
    case Spotify.available?() && Spotify.recent(conn.assigns.current_user.id) do
      {:ok, tracks} ->
        json(conn, %{items: tracks})

      {:error, :not_connected} ->
        conn |> put_status(:not_found) |> json(%{error: "Spotify não conectado."})

      false ->
        conn |> put_status(:not_found) |> json(%{error: "Spotify não configurado."})

      {:error, _} ->
        conn |> put_status(:bad_gateway) |> json(%{error: "Spotify indisponível agora."})
    end
  end

  defp serialize(%Jukeboxd.Catalog.Album{} = album), do: Serializers.album(album)
  defp serialize(other), do: other

  # Precisa bater exatamente com uma Redirect URI do painel: usa o host da própria requisição
  # (o cookie de sessão com o `state` é desse host). Em produção o esquema vem do endpoint (https).
  defp redirect_uri(conn) do
    url = JukeboxdWeb.Endpoint.config(:url) || []

    base =
      if url[:scheme] == "https",
        # em produção o host vem da configuração, não do header Host da requisição
        do: "https://#{url[:host] || conn.host}",
        else: "http://#{conn.host}:#{conn.port}"

    base <> "/api/spotify/callback"
  end
end

defmodule Jukeboxd.Deezer do
  @moduledoc """
  Capas de álbum pela API pública da Deezer (sem chave), usada quando o Cover Art Archive não
  tem a capa. Tem bem mais discos brasileiros. Behaviour para Mox nos testes.
  """
  @callback search_albums(String.t(), String.t()) :: {:ok, [map()]} | {:error, term()}

  def client, do: Application.get_env(:jukeboxd, :deezer_client, Jukeboxd.Deezer.Client)

  @doc "URL da capa (1000 px) do álbum com o mesmo título e artista, ou `nil`. Nunca levanta erro."
  def cover_url(title, artist) when is_binary(title) and is_binary(artist) do
    key = {:deezer_cover, key(title), key(artist)}

    case Cachex.get(:jukeboxd_cache, key) do
      {:ok, {:cached, url}} ->
        url

      _ ->
        case lookup(title, artist) do
          {:ok, url} ->
            Cachex.put(:jukeboxd_cache, key, {:cached, url}, expire: :timer.hours(24 * 7))
            url

          :error ->
            nil
        end
    end
  end

  def cover_url(_title, _artist), do: nil

  defp lookup(title, artist) do
    case client().search_albums(base(title), artist) do
      {:ok, albums} ->
        {t, a} = {key(base(title)), key(artist)}

        found =
          Enum.find(albums, fn album ->
            key(base(album["title"] || "")) == t and
              same_artist?(key(get_in(album, ["artist", "name"]) || ""), a)
          end)

        {:ok, found && (found["cover_xl"] || found["cover_big"])}

      _ ->
        :error
    end
  rescue
    _ -> :error
  end

  # título-base: "Divino Maravilhoso: Gal Costa Interpreta…" e "Divino Maravilhoso - Gal…" batem
  defp base(title), do: title |> String.split(~r/:\s|\s-\s/u, parts: 2) |> hd()

  # mesma comparação do Spotify: sem acento, caixa, sufixos como "(Ao Vivo)" e pontuação
  defp key(text) do
    text
    |> Jukeboxd.Spotify.strip_suffix()
    |> Jukeboxd.Catalog.fold()
    |> String.replace("&", " e ")
    |> String.replace(~r/[^\p{L}\p{N}]+/u, " ")
    |> String.trim()
  end

  defp same_artist?(a, b),
    do:
      a == b or
        (String.length(a) >= 4 and String.length(b) >= 4 and
           (String.contains?(a, b) or String.contains?(b, a)))
end

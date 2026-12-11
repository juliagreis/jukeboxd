defmodule JukeboxdWeb.HomeController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Library, Parallel, Social}
  alias JukeboxdWeb.Serializers

  @doc """
  GET /api/home: todas as seções do início numa só requisição. As seções são independentes e
  rodam em paralelo (até 3 conexões do banco); se uma falhar, vira lista vazia.
  """
  def index(conn, _params) do
    user = conn.assigns.current_user

    sections = [
      {:popular, [], fn -> public(:popular, %{"limit" => "30", "sort" => "weekly"}) end},
      {:newest, [],
       fn -> public(:newest, %{"limit" => "24", "sort" => "year", "covered" => "1"}) end},
      {:recommendations, [], fn -> recommendations(user) end},
      {:suggestions, [], fn -> Enum.map(Social.suggestions(user, 10), &Serializers.user/1) end},
      {:lastRating, nil, fn -> user && last_rating(user) end},
      {:feed, [],
       fn -> user |> viewer_id() |> Social.feed_items() |> Enum.map(&Serializers.feed_item/1) end}
    ]

    json(conn, Parallel.run(sections))
  end

  # iguais para todo mundo: cache de 60 s (0 nos testes desliga)
  defp public(key, params) do
    case Application.get_env(:jukeboxd, :public_cache_ttl, :timer.seconds(60)) do
      0 ->
        albums(params)

      ttl ->
        {_status, value} =
          Cachex.fetch(:jukeboxd_cache, {:home, key}, fn _ ->
            {:commit, albums(params), expire: ttl}
          end)

        value
    end
  end

  defp albums(params), do: params |> Catalog.list_albums() |> Enum.map(&Serializers.album/1)

  # visitante: os melhor avaliados no lugar das recomendações
  defp recommendations(nil), do: public(:top, %{"limit" => "6", "sort" => "rating"})

  defp recommendations(user) do
    Enum.map(Catalog.recommendations(user.id), fn {album, reason} ->
      Serializers.album(album, %{recommendationReason: reason})
    end)
  end

  defp last_rating(user) do
    case Library.list_user_ratings(user.id, %{"limit" => "1"}).items do
      [item | _] ->
        Serializers.album(item.album, %{
          userRating: item.rating,
          ratedAt: item.rated_at,
          favorited: item.favorited,
          reviewed: item.reviewed
        })

      [] ->
        nil
    end
  end

  defp viewer_id(nil), do: nil
  defp viewer_id(user), do: user.id
end

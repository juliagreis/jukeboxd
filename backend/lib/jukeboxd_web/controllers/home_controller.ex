defmodule JukeboxdWeb.HomeController do
  use JukeboxdWeb, :controller

  alias Jukeboxd.{Catalog, Library, Social}
  alias JukeboxdWeb.{FeedController, Serializers}

  @doc """
  GET /api/home: todas as seções do início numa só requisição, consultadas em sequência
  (uma conexão do banco por vez). Cada seção é independente: se uma falhar, vira lista vazia.
  """
  def index(conn, _params) do
    user = conn.assigns.current_user

    json(conn, %{
      popular: section([], fn -> albums(%{"limit" => "30", "sort" => "weekly"}) end),
      newest:
        section([], fn -> albums(%{"limit" => "24", "sort" => "year", "covered" => "1"}) end),
      recommendations: section([], fn -> recommendations(user) end),
      suggestions:
        section([], fn -> Enum.map(Social.suggestions(user, 10), &Serializers.user/1) end),
      lastRating: section(nil, fn -> user && last_rating(user) end),
      feed: section([], fn -> FeedController.items(user) end)
    })
  end

  defp albums(params), do: params |> Catalog.list_albums() |> Enum.map(&Serializers.album/1)

  # visitante: os mais bem avaliados no lugar das recomendações
  defp recommendations(nil), do: albums(%{"limit" => "6", "sort" => "rating"})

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

  defp section(default, fun) do
    fun.()
  rescue
    _ -> default
  end
end

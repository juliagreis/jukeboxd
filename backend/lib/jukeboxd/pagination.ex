defmodule Jukeboxd.Pagination do
  @moduledoc """
  Utilitários de paginação: suporta `limit`/`page` e cursores opacos em Base64 URL-safe.
  """

  @max_limit 100

  def limit_offset(params, default_limit \\ 24) do
    limit = clamp_limit(params["limit"], default_limit)
    {limit, (page(params) - 1) * limit}
  end

  def cursor_limit_offset(params, default_limit \\ 24) do
    limit = clamp_limit(params["limit"], default_limit)

    offset =
      case decode_cursor(params["cursor"]) do
        {:ok, %{"offset" => off}} when is_integer(off) and off >= 0 ->
          off

        _ ->
          (page(params) - 1) * limit
      end

    {limit, offset}
  end

  @doc "Recebe `limit + 1` itens, devolve `{items, next_cursor}`."
  def slice_cursor(rows, limit, offset) do
    if length(rows) > limit do
      {Enum.take(rows, limit), encode_cursor(%{"offset" => offset + limit})}
    else
      {rows, nil}
    end
  end

  def encode_cursor(map) when is_map(map) do
    map |> Jason.encode!() |> Base.url_encode64(padding: false)
  end

  def decode_cursor(cursor) when is_binary(cursor) and cursor != "" do
    with {:ok, json} <- Base.url_decode64(cursor, padding: false),
         {:ok, map} when is_map(map) <- Jason.decode(json) do
      {:ok, map}
    else
      _ -> :error
    end
  end

  def decode_cursor(_), do: :error

  @doc "Página pedida em `params[\"page\"]`, 1 se ausente ou inválida."
  def page(params), do: params |> Map.get("page") |> to_int(1) |> max(1)

  def clamp_limit(raw, default_limit \\ 24) do
    raw |> to_int(default_limit) |> max(1) |> min(@max_limit)
  end

  defp to_int(value, _default) when is_integer(value), do: value

  defp to_int(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {n, ""} -> n
      # "5abc" ou texto qualquer: usa o padrão em vez de lançar CaseClauseError (500)
      _ -> default
    end
  end

  defp to_int(_value, default), do: default
end

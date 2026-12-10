defmodule Jukeboxd.Parallel do
  @moduledoc """
  Roda seções independentes de uma resposta em paralelo. `max_concurrency` baixo para não
  esgotar o pool do banco (cada tarefa usa uma conexão). Seção que falha ou estoura o tempo
  vira o valor padrão dela. As tarefas herdam `$callers`, então o sandbox do Ecto e o Mox
  funcionam nos testes.
  """

  @doc "`sections` é `[{chave, padrão, fun}]`; devolve um mapa `chave => resultado`."
  def run(sections, opts \\ []) do
    results =
      Task.async_stream(sections, fn {_key, default, fun} -> safe(fun, default) end,
        max_concurrency: Keyword.get(opts, :max_concurrency, 3),
        timeout: Keyword.get(opts, :timeout, 15_000),
        on_timeout: :kill_task,
        ordered: true
      )

    sections
    |> Enum.zip(results)
    |> Map.new(fn
      {{key, _, _}, {:ok, value}} -> {key, value}
      {{key, default, _}, _} -> {key, default}
    end)
  end

  defp safe(fun, default) do
    fun.()
  rescue
    _ -> default
  catch
    :exit, _ -> default
  end

  @doc "Cache curto para seções públicas iguais para todos; `ttl` 0 (testes) desliga."
  def cached(key, fun) do
    ttl = Application.get_env(:jukeboxd, :public_cache_ttl, :timer.seconds(60))

    if ttl == 0 do
      fun.()
    else
      case Cachex.fetch(:jukeboxd_cache, key, fn _ -> {:commit, fun.(), expire: ttl} end) do
        {_status, value} -> value
      end
    end
  end
end

defmodule Jukeboxd.ParallelTest do
  use ExUnit.Case, async: true

  alias Jukeboxd.Parallel

  test "seções rodam em paralelo e a que falha vira o padrão" do
    slow = fn -> Process.sleep(200) end

    {micros, result} =
      :timer.tc(fn ->
        Parallel.run([
          {:a, [], fn -> slow.() && [1] end},
          {:b, [], fn -> slow.() && raise "falhou" end},
          {:c, nil, fn -> slow.() && :ok end}
        ])
      end)

    assert result == %{a: [1], b: [], c: :ok}
    assert micros < 500_000
  end

  test "seção que estoura o tempo vira o padrão" do
    assert %{a: []} = Parallel.run([{:a, [], fn -> Process.sleep(500) end}], timeout: 50)
  end
end

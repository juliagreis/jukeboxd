defmodule Jukeboxd.PaginationTest do
  use ExUnit.Case, async: true

  alias Jukeboxd.Pagination

  describe "limit_offset/2" do
    test "usa o limite padrão e a primeira página" do
      assert Pagination.limit_offset(%{}) == {24, 0}
    end

    test "calcula o deslocamento pela página" do
      assert Pagination.limit_offset(%{"limit" => "10", "page" => "3"}) == {10, 20}
    end

    test "limita o máximo a 100 e o mínimo a 1" do
      assert {100, 0} = Pagination.limit_offset(%{"limit" => "5000"})
      assert {1, 0} = Pagination.limit_offset(%{"limit" => "0"})
    end

    test "texto inválido cai no padrão em vez de quebrar" do
      assert Pagination.limit_offset(%{"limit" => "5abc", "page" => "x"}) == {24, 0}
    end

    test "página menor que 1 vira a primeira" do
      assert {24, 0} = Pagination.limit_offset(%{"page" => "-4"})
    end
  end

  describe "cursores" do
    test "codifica e decodifica um cursor" do
      cursor = Pagination.encode_cursor(%{"offset" => 48})
      assert {:ok, %{"offset" => 48}} = Pagination.decode_cursor(cursor)
    end

    test "cursor inválido ou vazio devolve :error" do
      assert Pagination.decode_cursor("não é base64!") == :error
      assert Pagination.decode_cursor("") == :error
      assert Pagination.decode_cursor(nil) == :error
    end

    test "cursor_limit_offset prefere o cursor e cai na página" do
      cursor = Pagination.encode_cursor(%{"offset" => 30})
      assert Pagination.cursor_limit_offset(%{"cursor" => cursor, "limit" => "10"}) == {10, 30}
      assert Pagination.cursor_limit_offset(%{"cursor" => "lixo", "page" => "2"}) == {24, 24}
    end

    test "slice_cursor devolve o próximo cursor só quando há mais itens" do
      assert {[1, 2], cursor} = Pagination.slice_cursor([1, 2, 3], 2, 10)
      assert {:ok, %{"offset" => 12}} = Pagination.decode_cursor(cursor)
      assert {[1, 2], nil} = Pagination.slice_cursor([1, 2], 2, 0)
    end
  end
end

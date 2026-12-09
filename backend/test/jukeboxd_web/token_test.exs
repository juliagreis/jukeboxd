defmodule JukeboxdWeb.TokenTest do
  use ExUnit.Case, async: true

  alias JukeboxdWeb.Token

  test "token assinado é verificado e devolve o id do usuário" do
    token = Token.sign(%{id: "user-123"})
    assert {:ok, "user-123"} = Token.verify(token)
  end

  test "token adulterado ou de outro tipo é rejeitado" do
    token = Token.sign(%{id: "user-123"})
    assert {:error, _} = Token.verify(token <> "x")
    assert {:error, :invalid} = Token.verify(nil)
  end
end

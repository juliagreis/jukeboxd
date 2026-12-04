defmodule JukeboxdWeb.Token do
  @moduledoc """
  Token de autenticação assinado (Phoenix.Token). O front guarda o token e o
  envia no header `Authorization: Bearer <token>`.
  """

  @salt "jukeboxd user auth"
  @max_age 60 * 60 * 24 * 30

  def sign(user), do: Phoenix.Token.sign(JukeboxdWeb.Endpoint, @salt, user.id)

  def verify(token) when is_binary(token),
    do: Phoenix.Token.verify(JukeboxdWeb.Endpoint, @salt, token, max_age: @max_age)

  def verify(_), do: {:error, :invalid}
end

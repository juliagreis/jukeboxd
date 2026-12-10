defmodule Jukeboxd.Spotify.EncryptedString do
  @moduledoc "Texto criptografado em repouso (AES-GCM via Plug.Crypto), com chave derivada do secret_key_base."
  use Ecto.Type

  alias Plug.Crypto.{KeyGenerator, MessageEncryptor}

  def type, do: :string

  def cast(value) when is_binary(value), do: {:ok, value}
  def cast(_), do: :error

  def dump(value) when is_binary(value) do
    {secret, sign} = keys()
    {:ok, MessageEncryptor.encrypt(value, secret, sign)}
  end

  def dump(_), do: :error

  def load(value) when is_binary(value) do
    {secret, sign} = keys()
    MessageEncryptor.decrypt(value, secret, sign)
  end

  defp keys do
    base = Application.fetch_env!(:jukeboxd, JukeboxdWeb.Endpoint)[:secret_key_base]
    cache = Plug.Crypto.Keys

    {KeyGenerator.generate(base, "spotify token", cache: cache),
     KeyGenerator.generate(base, "spotify token sign", cache: cache)}
  end
end

defmodule Jukeboxd.Schema do
  @moduledoc """
  Configuração comum a todos os schemas Ecto do projeto:
  chaves primárias UUID e timestamps em `utc_datetime`.

  Uso: `use Jukeboxd.Schema`
  """

  defmacro __using__(_opts) do
    quote do
      use Ecto.Schema
      import Ecto.Changeset

      @primary_key {:id, :binary_id, autogenerate: true}
      @foreign_key_type :binary_id
      @timestamps_opts [type: :utc_datetime]
    end
  end
end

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
      import Jukeboxd.Schema, only: [cast_message: 2]

      @primary_key {:id, :binary_id, autogenerate: true}
      @foreign_key_type :binary_id
      @timestamps_opts [type: :utc_datetime]
    end
  end

  @doc "Mensagem em português para valor de tipo errado (o padrão do Ecto é inglês)."
  def cast_message(_field, _meta), do: "valor inválido"
end

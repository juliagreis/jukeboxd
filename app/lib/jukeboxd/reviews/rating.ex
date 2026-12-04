defmodule Jukeboxd.Reviews.Rating do
  use Jukeboxd.Schema

  @values Enum.map(1..10, &(&1 / 2))

  schema "ratings" do
    field :value, :float

    belongs_to :user, Jukeboxd.Accounts.User
    belongs_to :album, Jukeboxd.Catalog.Album

    timestamps()
  end

  def changeset(rating, attrs) do
    rating
    |> cast(attrs, [:value], message: &cast_message/2)
    |> validate_value(:value)
    |> check_constraint(:value, name: :value_range, message: "deve estar entre 0,5 e 5")
  end

  @doc "Nota obrigatória, de 0,5 a 5, de meio em meio. Usada também pela resenha."
  def validate_value(changeset, field) do
    changeset
    |> validate_required([field], message: "informe uma nota")
    |> validate_inclusion(field, @values, message: "deve ser de 0,5 a 5, de meio em meio")
  end
end

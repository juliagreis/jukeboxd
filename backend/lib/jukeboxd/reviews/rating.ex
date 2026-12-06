defmodule Jukeboxd.Reviews.Rating do
  @moduledoc false
  use Jukeboxd.Schema

  schema "ratings" do
    field(:value, :integer)

    belongs_to(:user, Jukeboxd.Accounts.User)
    belongs_to(:album, Jukeboxd.Catalog.Album)
    belongs_to(:track, Jukeboxd.Catalog.Track)

    timestamps()
  end

  def changeset(rating, attrs) do
    rating
    |> cast(attrs, [:value])
    |> validate_required([:value], message: "informe uma nota")
    |> validate_number(:value,
      greater_than_or_equal_to: 1,
      less_than_or_equal_to: 10,
      message: "deve estar entre 1 e 10"
    )
    |> check_constraint(:value, name: :value_range, message: "deve estar entre 1 e 10")
  end
end

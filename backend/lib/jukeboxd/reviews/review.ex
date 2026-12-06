defmodule Jukeboxd.Reviews.Review do
  @moduledoc false
  use Jukeboxd.Schema

  schema "reviews" do
    field(:body, :string)
    field(:deleted_at, :utc_datetime)

    belongs_to(:user, Jukeboxd.Accounts.User)
    belongs_to(:album, Jukeboxd.Catalog.Album)
    belongs_to(:track, Jukeboxd.Catalog.Track)

    timestamps()
  end

  def changeset(review, attrs) do
    review
    |> cast(attrs, [:body])
    |> update_change(:body, &String.trim/1)
    |> validate_required([:body], message: "escreva sua resenha")
    |> validate_length(:body, min: 3, max: 5000, message: "deve ter entre 3 e 5000 caracteres")
  end
end

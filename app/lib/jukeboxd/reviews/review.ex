defmodule Jukeboxd.Reviews.Review do
  use Jukeboxd.Schema

  alias Jukeboxd.Reviews.Rating

  schema "reviews" do
    field :body, :string
    # a nota fica na tabela ratings; aqui ela só passa pelo formulário
    field :rating, :float, virtual: true

    belongs_to :user, Jukeboxd.Accounts.User
    belongs_to :album, Jukeboxd.Catalog.Album

    timestamps()
  end

  def changeset(review, attrs) do
    review
    |> cast(attrs, [:body, :rating], message: &cast_message/2)
    |> update_change(:body, &(&1 && String.trim(&1)))
    |> validate_required([:body], message: "escreva sua resenha")
    |> validate_length(:body, min: 3, max: 5000, message: "deve ter entre 3 e 5000 caracteres")
    |> Rating.validate_value(:rating)
    |> unique_constraint(:album_id,
      name: :reviews_user_id_album_id_index,
      message: "você já escreveu uma resenha para este álbum"
    )
  end
end

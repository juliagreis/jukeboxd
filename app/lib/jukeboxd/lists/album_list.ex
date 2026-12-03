defmodule Jukeboxd.Lists.AlbumList do
  use Jukeboxd.Schema

  schema "lists" do
    field :title, :string
    field :description, :string

    belongs_to :user, Jukeboxd.Accounts.User

    has_many :items, Jukeboxd.Lists.ListItem,
      foreign_key: :list_id,
      preload_order: [asc: :inserted_at, asc: :id]

    timestamps()
  end

  def changeset(list, attrs) do
    list
    |> cast(attrs, [:title, :description], message: &cast_message/2)
    |> update_change(:title, &(&1 && String.trim(&1)))
    |> validate_required([:title], message: "não pode ficar em branco")
    |> validate_length(:title,
      max: 100,
      count: :codepoints,
      message: "deve ter até 100 caracteres"
    )
    |> validate_length(:description, max: 1000, message: "deve ter até 1000 caracteres")
  end
end

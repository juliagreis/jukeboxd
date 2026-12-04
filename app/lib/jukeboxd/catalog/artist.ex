defmodule Jukeboxd.Catalog.Artist do
  use Jukeboxd.Schema

  schema "artists" do
    field :mbid, :string
    field :name, :string
    field :image_url, :string
    field :albums_count, :integer, virtual: true

    has_many :albums, Jukeboxd.Catalog.Album

    timestamps()
  end

  def changeset(artist, attrs) do
    artist
    |> cast(attrs, [:mbid, :name, :image_url])
    |> validate_required([:name])
    |> unique_constraint(:mbid)
  end
end

defmodule Jukeboxd.Catalog.Track do
  use Jukeboxd.Schema

  schema "tracks" do
    field :position, :integer
    field :title, :string
    field :length_seconds, :integer

    belongs_to :album, Jukeboxd.Catalog.Album

    timestamps()
  end

  def changeset(track, attrs) do
    track
    |> cast(attrs, [:position, :title, :length_seconds, :album_id])
    |> validate_required([:position, :title, :album_id])
    |> assoc_constraint(:album)
  end
end

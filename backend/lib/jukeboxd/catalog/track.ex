defmodule Jukeboxd.Catalog.Track do
  @moduledoc false
  use Jukeboxd.Schema

  schema "tracks" do
    field(:mbid, :string)
    field(:position, :integer)
    field(:disc_number, :integer, default: 1)
    field(:title, :string)
    field(:length_ms, :integer)
    field(:length_seconds, :integer)

    belongs_to(:album, Jukeboxd.Catalog.Album)

    timestamps()
  end

  def changeset(track, attrs) do
    track
    |> cast(attrs, [
      :mbid,
      :position,
      :disc_number,
      :title,
      :length_ms,
      :length_seconds,
      :album_id
    ])
    |> validate_required([:position, :title, :album_id])
    |> assoc_constraint(:album)
  end
end

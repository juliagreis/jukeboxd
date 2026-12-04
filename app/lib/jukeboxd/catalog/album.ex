defmodule Jukeboxd.Catalog.Album do
  use Jukeboxd.Schema

  schema "albums" do
    field :mbid, :string
    field :title, :string
    field :release_year, :integer
    field :genre, :string
    field :cover_url, :string
    # agregados recalculados sempre que uma nota é criada/alterada/removida
    field :rating_avg, :float, default: 0.0
    field :ratings_count, :integer, default: 0

    belongs_to :artist, Jukeboxd.Catalog.Artist
    has_many :tracks, Jukeboxd.Catalog.Track

    timestamps()
  end

  def changeset(album, attrs) do
    album
    |> cast(attrs, [:mbid, :title, :release_year, :genre, :cover_url, :artist_id])
    |> validate_required([:title, :artist_id])
    |> unique_constraint(:mbid)
    |> assoc_constraint(:artist)
  end
end

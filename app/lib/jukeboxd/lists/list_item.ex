defmodule Jukeboxd.Lists.ListItem do
  use Jukeboxd.Schema

  schema "list_items" do
    belongs_to :list, Jukeboxd.Lists.AlbumList
    belongs_to :album, Jukeboxd.Catalog.Album

    # os microssegundos dão a ordem dos álbuns na lista
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end

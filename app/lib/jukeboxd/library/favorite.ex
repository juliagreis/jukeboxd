defmodule Jukeboxd.Library.Favorite do
  use Jukeboxd.Schema

  schema "favorites" do
    belongs_to :user, Jukeboxd.Accounts.User
    belongs_to :album, Jukeboxd.Catalog.Album

    timestamps(updated_at: false)
  end
end

defmodule Jukeboxd.Library.Favorite do
  @moduledoc false
  use Jukeboxd.Schema

  schema "favorites" do
    belongs_to(:user, Jukeboxd.Accounts.User)
    belongs_to(:album, Jukeboxd.Catalog.Album)
    belongs_to(:track, Jukeboxd.Catalog.Track)

    timestamps(updated_at: false)
  end
end

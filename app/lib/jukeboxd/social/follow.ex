defmodule Jukeboxd.Social.Follow do
  use Jukeboxd.Schema

  schema "follows" do
    belongs_to :follower, Jukeboxd.Accounts.User
    belongs_to :followed, Jukeboxd.Accounts.User

    timestamps(updated_at: false)
  end
end

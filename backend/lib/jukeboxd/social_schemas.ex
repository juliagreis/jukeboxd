defmodule Jukeboxd.Catalog.Genre do
  @moduledoc false
  use Jukeboxd.Schema

  schema "genres" do
    field(:name, :string)
    timestamps()
  end
end

defmodule Jukeboxd.Catalog.AlbumGenre do
  @moduledoc false
  use Jukeboxd.Schema
  @primary_key false
  schema "album_genres" do
    belongs_to(:album, Jukeboxd.Catalog.Album, primary_key: true)
    belongs_to(:genre, Jukeboxd.Catalog.Genre, primary_key: true)
  end
end

defmodule Jukeboxd.Social.Follow do
  @moduledoc false
  use Jukeboxd.Schema
  @primary_key false
  schema "follows" do
    belongs_to(:follower, Jukeboxd.Accounts.User, primary_key: true)
    belongs_to(:followee, Jukeboxd.Accounts.User, primary_key: true)
    timestamps(updated_at: false)
  end
end

defmodule Jukeboxd.Reviews.ReviewLike do
  @moduledoc false
  use Jukeboxd.Schema
  @primary_key false
  schema "review_likes" do
    belongs_to(:review, Jukeboxd.Reviews.Review, primary_key: true)
    belongs_to(:user, Jukeboxd.Accounts.User, primary_key: true)
    timestamps(updated_at: false)
  end
end

defmodule Jukeboxd.Reviews.ReviewComment do
  @moduledoc false
  use Jukeboxd.Schema

  schema "review_comments" do
    field(:body, :string)
    belongs_to(:review, Jukeboxd.Reviews.Review)
    belongs_to(:user, Jukeboxd.Accounts.User)
    timestamps()
  end
end

defmodule Jukeboxd.Lists.List do
  @moduledoc false
  use Jukeboxd.Schema

  schema "lists" do
    field(:title, :string)
    field(:description, :string)
    field(:is_public, :boolean, default: true)
    field(:kind, :string)
    field(:ranked, :boolean, default: false)
    field(:cover_url, :string)
    field(:likes_count, :integer, default: 0)
    field(:items_count, :integer, default: 0)
    belongs_to(:user, Jukeboxd.Accounts.User)
    timestamps()
  end
end

defmodule Jukeboxd.Lists.ListItem do
  @moduledoc false
  use Jukeboxd.Schema

  schema "list_items" do
    field(:position, :integer)
    field(:note, :string)
    belongs_to(:list, Jukeboxd.Lists.List)
    belongs_to(:album, Jukeboxd.Catalog.Album)
    belongs_to(:track, Jukeboxd.Catalog.Track)
    timestamps()
  end
end

defmodule Jukeboxd.Lists.ListLike do
  @moduledoc false
  use Jukeboxd.Schema
  @primary_key false
  schema "list_likes" do
    belongs_to(:list, Jukeboxd.Lists.List, primary_key: true)
    belongs_to(:user, Jukeboxd.Accounts.User, primary_key: true)
    timestamps(updated_at: false)
  end
end

defmodule Jukeboxd.Lists.ListFollow do
  @moduledoc false
  use Jukeboxd.Schema
  @primary_key false
  schema "list_follows" do
    belongs_to(:list, Jukeboxd.Lists.List, primary_key: true)
    belongs_to(:user, Jukeboxd.Accounts.User, primary_key: true)
    timestamps(updated_at: false)
  end
end

defmodule Jukeboxd.Social.Activity do
  @moduledoc false
  use Jukeboxd.Schema

  schema "activities" do
    field(:verb, :string)
    field(:target_type, :string)
    field(:target_id, :binary_id)
    field(:metadata, :map, default: %{})
    belongs_to(:actor, Jukeboxd.Accounts.User)
    timestamps(updated_at: false)
  end
end

defmodule Jukeboxd.Social.Notification do
  @moduledoc false
  use Jukeboxd.Schema

  schema "notifications" do
    field(:type, :string)
    field(:read_at, :utc_datetime)
    belongs_to(:recipient, Jukeboxd.Accounts.User)
    belongs_to(:actor, Jukeboxd.Accounts.User)
    belongs_to(:review, Jukeboxd.Reviews.Review)
    belongs_to(:list, Jukeboxd.Lists.List)
    belongs_to(:album, Jukeboxd.Catalog.Album)
    timestamps(updated_at: false)
  end
end

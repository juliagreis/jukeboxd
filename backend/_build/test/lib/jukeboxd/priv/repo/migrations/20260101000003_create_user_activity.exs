defmodule Jukeboxd.Repo.Migrations.CreateUserActivity do
  use Ecto.Migration

  def change do
    create table(:ratings, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all); add :track_id, references(:tracks, type: :binary_id, on_delete: :delete_all); add :value, :smallint, null: false; timestamps(type: :utc_datetime)
    end
    item_constraints(:ratings); create constraint(:ratings, :value_range, check: "value BETWEEN 1 AND 10"); item_indexes(:ratings, :user_id); create index(:ratings, [:album_id])
    create table(:reviews, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all); add :track_id, references(:tracks, type: :binary_id, on_delete: :delete_all); add :body, :text, null: false; add :deleted_at, :utc_datetime; timestamps(type: :utc_datetime)
    end
    item_constraints(:reviews); create index(:reviews, [:album_id, :inserted_at])
    create table(:review_likes, primary_key: false) do
      add :review_id, references(:reviews, type: :binary_id, on_delete: :delete_all), primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), primary_key: true; timestamps(type: :utc_datetime, updated_at: false)
    end
    create table(:review_comments, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :review_id, references(:reviews, type: :binary_id, on_delete: :delete_all), null: false; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false; add :body, :text, null: false; timestamps(type: :utc_datetime)
    end
    create table(:diary_entries, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false; add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all); add :track_id, references(:tracks, type: :binary_id, on_delete: :delete_all); add :listened_on, :date, null: false; add :note, :text; timestamps(type: :utc_datetime)
    end
    item_constraints(:diary_entries); create index(:diary_entries, [:user_id, :listened_on])
    create table(:favorites, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false; add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all); add :track_id, references(:tracks, type: :binary_id, on_delete: :delete_all); timestamps(type: :utc_datetime, updated_at: false)
    end
    item_constraints(:favorites); item_indexes(:favorites, :user_id)
    create table(:follows, primary_key: false) do
      add :follower_id, references(:users, type: :binary_id, on_delete: :delete_all), primary_key: true; add :followee_id, references(:users, type: :binary_id, on_delete: :delete_all), primary_key: true; timestamps(type: :utc_datetime, updated_at: false)
    end
    create constraint(:follows, :cannot_follow_self, check: "follower_id != followee_id"); create index(:follows, [:follower_id]); create index(:follows, [:followee_id])
    create table(:lists, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false; add :title, :string, null: false; add :description, :text; add :is_public, :boolean, null: false, default: true; add :kind, :string, null: false, default: "custom"; add :ranked, :boolean, null: false, default: false; add :likes_count, :integer, null: false, default: 0; add :items_count, :integer, null: false, default: 0; timestamps(type: :utc_datetime)
    end
    create table(:list_items, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :list_id, references(:lists, type: :binary_id, on_delete: :delete_all), null: false; add :album_id, references(:albums, type: :binary_id, on_delete: :delete_all); add :track_id, references(:tracks, type: :binary_id, on_delete: :delete_all); add :position, :integer, null: false; add :note, :text; timestamps(type: :utc_datetime)
    end
    item_constraints(:list_items); create unique_index(:list_items, [:list_id, :album_id], where: "album_id IS NOT NULL"); create unique_index(:list_items, [:list_id, :track_id], where: "track_id IS NOT NULL"); create unique_index(:list_items, [:list_id, :position])
    create table(:list_likes, primary_key: false) do
      add :list_id, references(:lists, type: :binary_id, on_delete: :delete_all), primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), primary_key: true; timestamps(type: :utc_datetime, updated_at: false)
    end
    create table(:list_follows, primary_key: false) do
      add :list_id, references(:lists, type: :binary_id, on_delete: :delete_all), primary_key: true; add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), primary_key: true; timestamps(type: :utc_datetime, updated_at: false)
    end
    create table(:activities, primary_key: false) do
      add :id, :binary_id, primary_key: true; add :actor_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false; add :verb, :string, null: false; add :target_type, :string; add :target_id, :binary_id; add :metadata, :map, null: false, default: %{}; timestamps(type: :utc_datetime, updated_at: false)
    end
    create index(:activities, [:actor_id, :inserted_at])
  end

  defp item_constraints(table), do: create constraint(table, :exactly_one_item, check: "num_nonnulls(album_id, track_id) = 1")
  defp item_indexes(table, user_field) do
    create unique_index(table, [user_field, :album_id], where: "album_id IS NOT NULL")
    create unique_index(table, [user_field, :track_id], where: "track_id IS NOT NULL")
  end
end

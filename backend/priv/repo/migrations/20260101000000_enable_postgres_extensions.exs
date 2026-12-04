defmodule Jukeboxd.Repo.Migrations.EnablePostgresExtensions do
  use Ecto.Migration

  def up do
    execute "CREATE EXTENSION IF NOT EXISTS citext"
    execute "CREATE EXTENSION IF NOT EXISTS pg_trgm"
    execute "CREATE EXTENSION IF NOT EXISTS unaccent"
    execute """
    CREATE OR REPLACE FUNCTION immutable_unaccent(text)
    RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE
    AS $$ SELECT unaccent('unaccent', $1) $$
    """
  end

  def down do
    execute "DROP FUNCTION IF EXISTS immutable_unaccent(text)"
    execute "DROP EXTENSION IF EXISTS unaccent"
    execute "DROP EXTENSION IF EXISTS pg_trgm"
    execute "DROP EXTENSION IF EXISTS citext"
  end
end

defmodule Jukeboxd.Repo.Migrations.AddSearchTrigramIndexes do
  use Ecto.Migration

  # As buscas do app usam `ILIKE '%termo%'` direto nas colunas. Os índices
  # anteriores (artists_name_trgm_idx e albums_title_trgm_idx) usam
  # immutable_unaccent(lower(...)), expressão que o ILIKE não consegue usar.
  # Estes índices GIN em gin_trgm_ops nas colunas cruas aceleram o ILIKE.
  # A coluna `users.handle` é citext e fica de fora de propósito.

  def up do
    execute "CREATE INDEX IF NOT EXISTS artists_name_ilike_idx ON artists USING gin (name gin_trgm_ops)"
    execute "CREATE INDEX IF NOT EXISTS albums_title_ilike_idx ON albums USING gin (title gin_trgm_ops)"
    execute "CREATE INDEX IF NOT EXISTS tracks_title_ilike_idx ON tracks USING gin (title gin_trgm_ops)"
    execute "CREATE INDEX IF NOT EXISTS users_name_ilike_idx ON users USING gin (name gin_trgm_ops)"
    execute "CREATE INDEX IF NOT EXISTS lists_title_ilike_idx ON lists USING gin (title gin_trgm_ops)"
  end

  def down do
    execute "DROP INDEX IF EXISTS lists_title_ilike_idx"
    execute "DROP INDEX IF EXISTS users_name_ilike_idx"
    execute "DROP INDEX IF EXISTS tracks_title_ilike_idx"
    execute "DROP INDEX IF EXISTS albums_title_ilike_idx"
    execute "DROP INDEX IF EXISTS artists_name_ilike_idx"
  end
end

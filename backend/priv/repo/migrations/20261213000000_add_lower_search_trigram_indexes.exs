defmodule Jukeboxd.Repo.Migrations.AddLowerSearchTrigramIndexes do
  use Ecto.Migration

  # Índices em lower(coluna), que é a expressão que a busca usa (`LIKE lower(...)`).
  # pg_trgm vem nos contrib do Postgres (Render incluso). Se o usuário do banco não puder criar
  # extensões, rode `CREATE EXTENSION pg_trgm` como superusuário antes do deploy.
  def up do
    execute("CREATE EXTENSION IF NOT EXISTS pg_trgm")

    for {table, column} <- [albums: :title, artists: :name, tracks: :title] do
      execute(
        "CREATE INDEX IF NOT EXISTS #{table}_lower_#{column}_trgm_idx ON #{table} USING gin (lower(#{column}) gin_trgm_ops)"
      )
    end
  end

  def down do
    for {table, column} <- [albums: :title, artists: :name, tracks: :title] do
      execute("DROP INDEX IF EXISTS #{table}_lower_#{column}_trgm_idx")
    end
  end
end

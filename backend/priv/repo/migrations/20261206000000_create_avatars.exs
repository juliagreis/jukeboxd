defmodule Jukeboxd.Repo.Migrations.CreateAvatars do
  use Ecto.Migration

  # Avatares ficam no banco: o disco de servidores como o Render é apagado a cada deploy.
  def change do
    create table(:avatars, primary_key: false) do
      add(:id, :binary_id, primary_key: true)
      add(:content_type, :string, null: false)
      add(:data, :binary, null: false)
      timestamps(type: :utc_datetime, updated_at: false)
    end
  end
end

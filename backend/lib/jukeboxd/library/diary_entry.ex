defmodule Jukeboxd.Library.DiaryEntry do
  @moduledoc false
  use Jukeboxd.Schema

  schema "diary_entries" do
    field(:listened_on, :date)
    field(:note, :string)

    belongs_to(:user, Jukeboxd.Accounts.User)
    belongs_to(:album, Jukeboxd.Catalog.Album)
    belongs_to(:track, Jukeboxd.Catalog.Track)

    timestamps()
  end

  def changeset(entry, attrs) do
    entry
    |> cast(attrs, [:listened_on, :note])
    |> put_default_date()
    |> validate_length(:note, max: 1000)
    |> validate_change(:listened_on, fn :listened_on, date ->
      # folga de 1 dia para fusos horários à frente do UTC
      if Date.compare(date, Date.add(Date.utc_today(), 1)) == :gt,
        do: [listened_on: "não pode estar no futuro"],
        else: []
    end)
  end

  defp put_default_date(changeset) do
    if get_field(changeset, :listened_on),
      do: changeset,
      else: put_change(changeset, :listened_on, Date.utc_today())
  end
end

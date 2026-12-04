defmodule Jukeboxd.Library.DiaryEntry do
  use Jukeboxd.Schema

  schema "diary_entries" do
    field :listened_on, :date
    field :note, :string

    belongs_to :user, Jukeboxd.Accounts.User
    belongs_to :album, Jukeboxd.Catalog.Album

    timestamps()
  end

  def changeset(entry, attrs) do
    entry
    |> cast(attrs, [:listened_on, :note], message: &cast_message/2)
    |> put_default_date()
    |> validate_length(:note, max: 1000, message: "deve ter até 1000 caracteres")
    |> validate_change(:listened_on, fn :listened_on, date ->
      cond do
        Date.after?(date, today()) -> [listened_on: "não pode estar no futuro"]
        date.year < 1900 -> [listened_on: "deve ser de 1900 em diante"]
        true -> []
      end
    end)
  end

  defp put_default_date(changeset) do
    # com data inválida não há campo, mas o erro precisa continuar
    if get_field(changeset, :listened_on) || changeset.errors[:listened_on],
      do: changeset,
      else: put_change(changeset, :listened_on, today())
  end

  @doc "Data de hoje no servidor, usada como padrão e como limite."
  def today, do: NaiveDateTime.to_date(NaiveDateTime.local_now())
end

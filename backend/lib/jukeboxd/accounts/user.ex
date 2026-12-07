defmodule Jukeboxd.Accounts.User do
  @moduledoc false
  use Jukeboxd.Schema

  @handle_format ~r/^[a-z0-9_.]{3,20}$/
  @email_format ~r/^[^\s@]+@[^\s@]+\.[^\s@]+$/
  @showcase_modes ~w(latest_rated top_rated current_album favorite most_listened)

  def showcase_modes, do: @showcase_modes

  schema "users" do
    field(:name, :string)
    field(:handle, :string)
    field(:email, :string)
    field(:password, :string, virtual: true, redact: true)
    field(:password_hash, :string, redact: true)
    field(:bio, :string)
    field(:avatar_url, :string)
    field(:showcase_mode, :string, default: "latest_rated")

    timestamps()
  end

  @doc "Changeset de cadastro: valida os dados e gera o hash PBKDF2 da senha."
  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [:name, :handle, :email, :password])
    |> normalize()
    |> validate_required([:name, :handle, :email, :password], message: "não pode ficar em branco")
    |> validate_name()
    |> validate_handle()
    |> validate_format(:email, @email_format, message: "informe um e-mail válido")
    |> validate_length(:email, max: 160)
    |> validate_length(:password,
      min: 8,
      max: 100,
      message: "deve ter entre 8 e 100 caracteres"
    )
    |> unique_constraint(:email, message: "já está em uso")
    |> unique_constraint(:handle, message: "já está em uso")
    |> hash_password()
  end

  @doc "Changeset de edição de perfil (não altera e-mail nem senha)."
  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [:name, :handle, :bio, :avatar_url, :showcase_mode])
    |> normalize()
    |> validate_required([:name, :handle], message: "não pode ficar em branco")
    |> validate_name()
    |> validate_handle()
    |> validate_length(:bio, max: 300)
    |> validate_length(:avatar_url, max: 500)
    |> validate_inclusion(:showcase_mode, @showcase_modes, message: "opção de destaque inválida")
    |> unique_constraint(:handle, message: "já está em uso")
  end

  @doc "Changeset para definir uma nova senha sem expor o hash ao chamador."
  def password_changeset(user, attrs) do
    user
    |> cast(attrs, [:password])
    |> validate_required([:password], message: "não pode ficar em branco")
    |> validate_length(:password, min: 8, max: 100, message: "deve ter entre 8 e 100 caracteres")
    |> hash_password()
  end

  defp validate_name(changeset),
    do:
      validate_length(changeset, :name,
        min: 2,
        max: 60,
        message: "deve ter entre 2 e 60 caracteres"
      )

  defp validate_handle(changeset),
    do:
      validate_format(changeset, :handle, @handle_format,
        message: "use de 3 a 20 letras, números, . ou _"
      )

  defp normalize(changeset) do
    changeset
    |> update_change(:name, &trim/1)
    |> update_change(:email, &normalize_email/1)
    |> update_change(:handle, &normalize_handle/1)
  end

  defp trim(nil), do: nil
  defp trim(value), do: String.trim(value)

  defp normalize_email(nil), do: nil
  defp normalize_email(value), do: value |> String.trim() |> String.downcase()

  defp normalize_handle(nil), do: nil

  defp normalize_handle(value),
    do: value |> String.trim() |> String.trim_leading("@") |> String.downcase()

  defp hash_password(%Ecto.Changeset{valid?: true, changes: %{password: password}} = changeset) do
    changeset
    |> put_change(:password_hash, Pbkdf2.hash_pwd_salt(password))
    |> delete_change(:password)
  end

  defp hash_password(changeset), do: changeset
end

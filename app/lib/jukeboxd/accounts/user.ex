defmodule Jukeboxd.Accounts.User do
  use Jukeboxd.Schema

  @handle_format ~r/\A[a-z0-9_.]{3,20}\z/
  @email_format ~r/\A[^\s@]+@[^\s@]+\.[^\s@]+\z/

  schema "users" do
    field :name, :string
    field :handle, :string
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :password_hash, :string, redact: true
    field :bio, :string
    field :avatar_url, :string

    timestamps()
  end

  @doc "Changeset de cadastro: valida os dados e gera o hash bcrypt da senha."
  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [:name, :handle, :email, :password], message: &cast_message/2)
    |> normalize()
    |> validate_required([:name, :handle, :email, :password], message: "não pode ficar em branco")
    |> validate_name()
    |> validate_handle()
    |> validate_format(:email, @email_format, message: "informe um e-mail válido")
    |> validate_length(:email,
      max: 160,
      count: :codepoints,
      message: "deve ter até 160 caracteres"
    )
    # bcrypt só considera os 72 primeiros bytes da senha
    |> validate_length(:password,
      min: 6,
      max: 72,
      count: :bytes,
      message: "deve ter entre 6 e 72 caracteres"
    )
    |> unique_constraint(:email, message: "já está em uso")
    |> unique_constraint(:handle, message: "já está em uso")
    |> hash_password()
  end

  @doc "Changeset de edição de perfil (não altera e-mail nem senha)."
  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [:name, :handle, :bio, :avatar_url], message: &cast_message/2)
    |> normalize()
    |> validate_required([:name, :handle], message: "não pode ficar em branco")
    |> validate_name()
    |> validate_handle()
    |> validate_length(:bio, max: 300, message: "deve ter até 300 caracteres")
    |> validate_length(:avatar_url,
      max: 255,
      count: :codepoints,
      message: "deve ter até 255 caracteres"
    )
    |> validate_change(:avatar_url, &validate_http_url/2)
    |> unique_constraint(:handle, message: "já está em uso")
  end

  @doc "Deixa o handle no formato gravado no banco: sem @ e em minúsculas."
  def normalize_handle(nil), do: nil

  def normalize_handle(value),
    do: value |> String.trim() |> String.trim_leading("@") |> String.downcase()

  def valid_handle?(handle), do: handle =~ @handle_format

  defp validate_http_url(field, value) do
    case URI.new(value) do
      {:ok, %URI{scheme: scheme, host: host}}
      when scheme in ["http", "https"] and host not in [nil, ""] ->
        []

      _ ->
        [{field, "use um endereço que comece com http:// ou https://"}]
    end
  end

  defp validate_name(changeset),
    do:
      validate_length(changeset, :name,
        min: 2,
        max: 60,
        count: :codepoints,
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

  defp hash_password(%Ecto.Changeset{valid?: true, changes: %{password: password}} = changeset) do
    changeset
    |> put_change(:password_hash, Bcrypt.hash_pwd_salt(password))
    |> delete_change(:password)
  end

  defp hash_password(changeset), do: changeset
end

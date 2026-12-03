defmodule Jukeboxd.Accounts do
  @moduledoc "Contexto de contas: cadastro, autenticação e perfil."

  import Ecto.Query, warn: false

  alias Jukeboxd.{Catalog, Repo}
  alias Jukeboxd.Accounts.User

  def get_user(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> Repo.get(User, uuid)
      :error -> nil
    end
  end

  def fetch_user_by_handle(handle) when is_binary(handle) do
    handle = User.normalize_handle(handle)

    with true <- User.valid_handle?(handle),
         %User{} = user <- Repo.get_by(User, handle: handle) do
      {:ok, user}
    else
      _ -> {:error, :not_found}
    end
  end

  def fetch_user_by_handle(_handle), do: {:error, :not_found}

  # shortcut: no máximo 100 resultados, trocar por paginação se o acervo crescer
  @doc "Busca por nome ou handle. Nunca por e-mail, que é privado."
  def search_users(q) do
    pattern = Catalog.like_pattern(q)

    Repo.all(
      from u in User,
        where: ilike(u.name, ^pattern) or ilike(u.handle, ^pattern),
        order_by: [asc: u.name, asc: u.id],
        limit: 100
    )
  end

  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Verifica e-mail e senha. Retorna `{:ok, user}` ou `{:error, :invalid_credentials}`.
  A mensagem de erro é a mesma para e-mail inexistente e senha errada.
  """
  def authenticate(email, password) when is_binary(email) and is_binary(password) do
    user = Repo.get_by(User, email: email |> String.trim() |> String.downcase())

    cond do
      user && Bcrypt.verify_pass(password, user.password_hash) ->
        {:ok, user}

      user ->
        {:error, :invalid_credentials}

      true ->
        # gasta o mesmo tempo de CPU para não revelar se o e-mail existe
        Bcrypt.no_user_verify()
        {:error, :invalid_credentials}
    end
  end

  def authenticate(_email, _password), do: {:error, :invalid_credentials}

  def update_profile(%User{} = user, attrs) do
    user
    |> User.profile_changeset(attrs)
    |> Repo.update()
  end

  def change_registration(attrs \\ %{}), do: User.registration_changeset(%User{}, attrs)

  def change_profile(%User{} = user, attrs \\ %{}), do: User.profile_changeset(user, attrs)
end

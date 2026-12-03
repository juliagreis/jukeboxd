defmodule Jukeboxd.AccountsTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.Accounts

  @valid %{
    "name" => "Marina Alves",
    "handle" => "@Marina.A",
    "email" => "Marina@Email.com",
    "password" => "senha123"
  }

  describe "register_user/1" do
    test "normaliza handle e e-mail e guarda só o hash da senha" do
      assert {:ok, user} = Accounts.register_user(@valid)
      assert user.handle == "marina.a"
      assert user.email == "marina@email.com"
      assert user.password_hash != "senha123"
      assert is_nil(user.password)
    end

    test "rejeita senha curta, handle inválido e e-mail inválido" do
      assert {:error, changeset} =
               Accounts.register_user(%{
                 @valid
                 | "password" => "123",
                   "handle" => "a!",
                   "email" => "x"
               })

      errors = errors_on(changeset)
      assert errors[:password]
      assert errors[:handle]
      assert errors[:email]
    end

    test "e-mail e handle são únicos" do
      assert {:ok, _} = Accounts.register_user(@valid)
      assert {:error, changeset} = Accounts.register_user(@valid)
      assert %{email: ["já está em uso"]} = errors_on(changeset)
    end
  end

  describe "authenticate/2" do
    setup do
      {:ok, user} = Accounts.register_user(@valid)
      %{user: user}
    end

    test "aceita a senha correta (e-mail sem diferenciar maiúsculas)", %{user: user} do
      assert {:ok, found} = Accounts.authenticate("MARINA@email.com", "senha123")
      assert found.id == user.id
    end

    test "rejeita senha errada e e-mail inexistente" do
      assert {:error, :invalid_credentials} = Accounts.authenticate("marina@email.com", "errada")
      assert {:error, :invalid_credentials} = Accounts.authenticate("nao@existe.com", "senha123")
    end
  end

  test "handle e e-mail com quebra de linha são recusados" do
    assert {:error, changeset} =
             Accounts.change_registration(%{
               @valid
               | "handle" => "mari\nb",
                 "email" => "a@b.com\nx"
             })
             |> Ecto.Changeset.apply_action(:insert)

    assert %{handle: _, email: _} = errors_on(changeset)
  end

  test "mensagens em português, inclusive para tipo errado" do
    assert {:error, changeset} =
             Accounts.register_user(%{
               @valid
               | "name" => %{},
                 "email" => String.duplicate("a", 160) <> "@b.co"
             })

    assert %{name: ["valor inválido"], email: ["deve ter até 160 caracteres"]} =
             errors_on(changeset)
  end

  describe "update_profile/2" do
    setup do
      %{user: user_fixture()}
    end

    test "aceita só foto http ou https com host, até 255 caracteres", %{user: user} do
      assert {:ok, _} = Accounts.update_profile(user, %{"avatar_url" => "https://x.com/a.png"})

      for url <- ["javascript:alert(1)", "data:text/html,x", "https://", "http:///a", "foto.png"] do
        assert {:error, changeset} = Accounts.update_profile(user, %{"avatar_url" => url})
        assert %{avatar_url: ["use um endereço" <> _]} = errors_on(changeset)
      end

      long = "https://x.com/" <> String.duplicate("a", 255)
      assert {:error, changeset} = Accounts.update_profile(user, %{"avatar_url" => long})
      assert %{avatar_url: ["deve ter até 255 caracteres"]} = errors_on(changeset)
    end

    test "bio longa é recusada e e-mail e senha não mudam", %{user: user} do
      assert {:error, changeset} =
               Accounts.update_profile(user, %{"bio" => String.duplicate("a", 301)})

      assert %{bio: ["deve ter até 300 caracteres"]} = errors_on(changeset)

      assert {:ok, updated} =
               Accounts.update_profile(user, %{
                 "name" => "Outro Nome",
                 "email" => "x@y.com",
                 "password" => "outra123"
               })

      assert updated.name == "Outro Nome"
      assert updated.email == user.email
      assert updated.password_hash == user.password_hash
    end
  end

  test "fetch_user_by_handle/1 aceita @ e maiúsculas e recusa formato inválido" do
    {:ok, user} = Accounts.register_user(@valid)
    assert {:ok, %{id: id}} = Accounts.fetch_user_by_handle("@Marina.A")
    assert id == user.id

    for handle <- ["ninguem", "a\0b", "", nil, "x!"] do
      assert {:error, :not_found} = Accounts.fetch_user_by_handle(handle)
    end
  end

  test "search_users/1 busca nome e handle, nunca e-mail" do
    {:ok, user} = Accounts.register_user(@valid)
    assert [%{id: id}] = Accounts.search_users("alves")
    assert id == user.id
    assert [_] = Accounts.search_users("marina.a")
    assert [] = Accounts.search_users("email.com")
  end

  test "get_user/1 com id inválido devolve nil" do
    assert Accounts.get_user(nil) == nil
    assert Accounts.get_user("abc") == nil
  end
end

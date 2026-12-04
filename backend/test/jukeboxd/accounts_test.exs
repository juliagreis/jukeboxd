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
end

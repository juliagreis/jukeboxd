# Executar o Jukeboxd localmente

O projeto Phoenix já está completo nesta pasta. É necessário PostgreSQL com um usuário `postgres`/`postgres`, ou ajustar `config/dev.exs` e fornecer `DATABASE_URL` em produção.

```powershell
cd backend
mix deps.get
mix ecto.create
mix ecto.migrate
mix run priv/repo/seeds.exs
mix phx.server
```

Abra `http://localhost:4000/index.html`. O front é servido pelo Phoenix na mesma origem, portanto a sessão usa cookie `HttpOnly`/`SameSite=Lax` e não armazena token no navegador. O seed cria, entre outros, `marina.a@jukeboxd.dev` com senha `senha123`.

Para Windows, `bcrypt_elixir` precisa de ferramentas de compilação C. Instale **Visual Studio Build Tools** com a carga *Desktop development with C++* (que fornece `nmake`), abra o *Developer PowerShell* correspondente e rode `mix deps.compile bcrypt_elixir` antes dos comandos acima.

Verificações usuais:

```powershell
mix format --check-formatted
mix test
curl http://localhost:4000/api/health
```

Cadastre uma conta por `register.html`, saia pelo menu e entre por `login.html`. As respostas de validação usam `422` e `{ "errors": { "campo": ["mensagem"] } }`.

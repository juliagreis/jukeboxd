# Executar o Jukeboxd localmente

O projeto Phoenix já está completo nesta pasta. É necessário PostgreSQL com um usuário `postgres`/`postgres`, ou ajustar `config/dev.exs` e fornecer `DATABASE_URL` em produção. As senhas usam `pbkdf2_elixir`, que não exige compilador C no Windows.

```powershell
cd backend
mix setup        # deps.get + ecto.create + ecto.migrate + seeds
mix phx.server
```

Abra `http://localhost:4000`. A busca consulta o MusicBrainz na primeira página de cada termo novo (resultado guardado por 24h), então álbuns que ainda não estão no banco aparecem e são importados; abrir um álbum importado traz as faixas e os gêneros. O front é servido pelo Phoenix na mesma origem, portanto a sessão usa cookie `HttpOnly`/`SameSite=Lax` e não armazena token no navegador. O seed cria, entre outros, `marina.a@jukeboxd.dev` com senha `senha123`.

Se já havia executado seeds antes da troca para PBKDF2, rode `mix run priv/repo/seeds.exs` uma vez para atualizar as senhas das contas de demonstração existentes. Isso não apaga o catálogo nem altera senhas de outras contas.

Em produção, configure um contato identificável para as requisições MusicBrainz antes de iniciar o release. Por exemplo, no PowerShell: `$env:MUSICBRAINZ_CONTACT = "seu-email-ou-site"`. O cliente aplica limite de chamadas e repetição com espera progressiva para falhas temporárias.

Verificações usuais:

```powershell
mix format --check-formatted
mix test
curl http://localhost:4000/api/health
```

Cadastre uma conta por `register.html`, saia pelo menu e entre por `login.html`. As respostas de validação usam `422` e `{ "errors": { "campo": ["mensagem"] } }`.

## Sincronizar os arquivos do site

Os arquivos-fonte do frontend ficam em `html/`, `css/` e `js/`. Depois de editar essas pastas, sincronize as alterações para o Phoenix com o script da raiz do projeto:

```powershell
cd ..
.\scripts\sync-static.ps1
cd backend
mix phx.server
```

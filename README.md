# Jukeboxd

Trabalho da disciplina INF 321 (UFV).

O Jukeboxd é um site para avaliar álbuns, escrever resenhas e guardar o que você ouviu.

Foi feito com Elixir, Phoenix (páginas em HEEx) e PostgreSQL com Ecto. O sistema está na pasta `app`. As pastas `html`, `css` e `js` são o front-end da F1.

## O que dá para fazer

- criar conta, entrar, sair e editar o perfil
- buscar álbuns, músicas, artistas, usuários e listas
- dar nota e escrever resenha de um álbum
- favoritar álbuns e registrar escutas no diário
- criar listas de álbuns
- seguir pessoas e ver o feed
- ver as estatísticas do ano

## Instalação

Você precisa de Elixir 1.17 ou mais novo, Erlang e PostgreSQL. Também precisa de internet para baixar as dependências e carregar as imagens.

### Windows

1. Instale o [Elixir](https://elixir-lang.org/install.html), que já inclui o Erlang.
2. Instale o [PostgreSQL](https://www.postgresql.org/download/windows/) com a senha `postgres` e a porta `5432`.
3. Instale o [Visual Studio Build Tools](https://visualstudio.microsoft.com/pt-br/visual-cpp-build-tools/) com a opção "Desenvolvimento para desktop com C++". Ele é necessário para o `bcrypt`, que protege as senhas.
4. Abra o "x64 Native Tools Command Prompt" e use ele nos próximos comandos.

Ainda não testamos no Windows.

### Mac

Com o [Homebrew](https://brew.sh) instalado:

```bash
brew install elixir postgresql@16
brew services start postgresql@16
export PATH="$(brew --prefix postgresql@16)/bin:$PATH"
createuser -s postgres
psql -d postgres -c "ALTER USER postgres PASSWORD 'postgres'"
```

### Baixar o projeto

```bash
git clone https://github.com/juliagreis/jukeboxd.git
cd jukeboxd/app
mix local.hex --force
mix local.rebar --force
```

## Configuração

O projeto usa o usuário `postgres`, a senha `postgres` e a porta `5432`. Se o seu banco for diferente, mude em `app/config/dev.exs` e `app/config/test.exs`.

## Execução

Na pasta `app`:

```bash
mix setup
mix phx.server
```

O primeiro comando instala as dependências, cria o banco e coloca os dados de exemplo. Depois é só abrir http://localhost:4000.

Conta de teste: `marina.a@jukeboxd.dev`, senha `senha123`. Essa conta e as senhas do projeto são só para uso local.

Outros comandos:

| Comando | Para que serve |
|---|---|
| `mix test` | rodar os testes |
| `mix ecto.migrate` | atualizar o banco depois de baixar uma versão nova |
| `mix ecto.reset` | recriar o banco (apaga tudo o que foi cadastrado) |

## Como o código está organizado

| Item da F2 | Onde está |
|---|---|
| Comunicação entre front e back | rotas em `lib/jukeboxd_web/router.ex`, controllers e páginas em `lib/jukeboxd_web/controllers` |
| Regras de negócio | `lib/jukeboxd` |
| Banco de dados | `priv/repo` e os schemas em `lib/jukeboxd` |
| Validação | changesets dos schemas |
| Erros | mensagens nos formulários e páginas 403, 404 e 500 |
| Login e permissões | `lib/jukeboxd_web/user_auth.ex`; só o dono altera seus dados |

Os caminhos são dentro da pasta `app`.

## Problemas comuns

- **Não conecta ao banco:** veja se o PostgreSQL está ligado e se a senha está certa.
- **Erro no `bcrypt` no Windows:** confira o passo 3, abra de novo o terminal do passo 4 e rode `mix deps.compile bcrypt_elixir --force`.
- **Site sem estilo:** rode `mix assets.build`.

## Ainda não foi feito

Recomendações, MusicBrainz, nota em músicas, seguir listas e exportação anual.

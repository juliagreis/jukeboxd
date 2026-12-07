# Jukeboxd

Aplicação web para avaliar álbuns e faixas, escrever resenhas, manter um diário de escutas e montar listas de música. Feita com HTML/CSS/JS no front-end e Elixir/Phoenix + PostgreSQL no back-end.

**Site no ar:** https://jukeboxd-zumb.onrender.com  
**Conta de teste:** `marina.a@jukeboxd.dev` / `senha123`  
*(No plano gratuito do Render, o primeiro acesso depois de um tempo parado pode levar cerca de 1 minuto.)*

## Como rodar localmente

As instruções detalhadas de PostgreSQL, migrações e seeds estão em [`backend/SETUP_BACKEND.md`](backend/SETUP_BACKEND.md). No resumo:

```sh
cd backend
mix setup
mix phx.server
```

Depois abra `http://localhost:4000`. O próprio Phoenix serve o front-end e a API na mesma origem.

## Estrutura do projeto

- `backend/` — API JSON em Phoenix, banco PostgreSQL/Ecto, migrações, seeds e testes ExUnit.
- `html/`, `css/`, `js/`, `images/` — arquivos editáveis do front-end.
- `backend/priv/static/` — cópia servida pelo Phoenix. Sempre que alterar `html/`, `css/`, `js/` ou `images/`, sincronize a partir da raiz:

```sh
# macOS / Linux
sh scripts/sync-static.sh
sh scripts/sync-static.sh --check

# Windows (PowerShell)
powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1
powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1 -Check
```

- [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) — resumo das funcionalidades implementadas e próximos passos.

## Testes e verificações

```sh
cd backend
mix format --check-formatted
mix compile --warnings-as-errors
mix credo
mix test
```

A CI (`.github/workflows/ci.yml`) roda formatação, compilação sem avisos, testes com PostgreSQL e checagem de sincronia do `priv/static` a cada push.

## Deploy no Render

O repositório inclui `backend/Dockerfile` e `render.yaml` configurados para deploy automático no Render:

1. Em [render.com](https://render.com), crie um novo **Blueprint** apontando para este repositório.
2. Ajuste o nome do banco em `fromDatabase` no `render.yaml` se estiver usando outro servidor PostgreSQL na sua conta.
3. A cada deploy o container executa as migrações, aplica as seeds (somente na primeira execução) e inicia o servidor. Os avatares são gravados no PostgreSQL (`avatars`) porque o disco do container é efêmero.

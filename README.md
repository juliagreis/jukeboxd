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

### Testes end-to-end (Playwright)

Os testes de navegador exercitam a interface real a partir de `html/`, `css/` e
`js/`. As respostas da API são simuladas; não é necessário iniciar Phoenix,
PostgreSQL ou ter dados cadastrados. Requer Node.js (inclui npm).

No PowerShell, a partir da raiz do repositório:

```powershell
npm install
npx playwright install chromium
npm run test:e2e
```

O Playwright inicia e encerra automaticamente um servidor local usado pelos
testes. O resultado final indica quantos cenários passaram ou falharam.

Há também uma suíte que roda contra o back-end de verdade, sem API simulada:
login com a conta das seeds, busca de um álbum no banco e uma nota que continua
gravada depois de recarregar a página. Ela precisa do PostgreSQL com o banco
criado (`cd backend` e `mix ecto.setup`, ver `backend/SETUP_BACKEND.md`); o
Playwright sobe o Phoenix sozinho:

```powershell
npm run test:e2e:integracao
```

### Verificações e testes do back-end

```sh
cd backend
mix format --check-formatted
mix compile --warnings-as-errors
mix credo
mix test
```

A CI (`.github/workflows/ci.yml`) roda as verificações e testes do back-end e as duas suítes Playwright a cada push e pull request.

## Deploy no Render

O repositório inclui `backend/Dockerfile` e `render.yaml` configurados para deploy automático no Render:

1. Em [render.com](https://render.com), crie um novo **Blueprint** apontando para este repositório.
2. Ajuste o nome do banco em `fromDatabase` no `render.yaml` se estiver usando outro servidor PostgreSQL na sua conta.
3. A cada deploy o container executa as migrações, aplica as seeds (somente na primeira execução) e inicia o servidor. Os avatares são gravados no PostgreSQL (`avatars`) porque o disco do container é efêmero.

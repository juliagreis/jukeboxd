# Jukeboxd

Plataforma social para registrar, avaliar e descobrir músicas e álbuns, inspirada no Letterboxd.

* **Front-end** (raiz do repositório): HTML5, CSS3 e JavaScript puro.
* **Back-end** (pasta `backend/`): API JSON em **Elixir + Phoenix**, banco **PostgreSQL** com **Ecto**, senhas com **bcrypt**.

```
jukeboxd/
├── index.html, login.html, ...   páginas do front-end
├── css/  js/                     estilos e scripts (js/api.js conversa com a API)
└── backend/                      projeto Phoenix (API)
    ├── lib/jukeboxd/             regras de negócio (contextos + schemas Ecto)
    ├── lib/jukeboxd_web/         router, controllers, plugs, serializers
    ├── priv/repo/migrations/     tabelas do banco
    ├── priv/repo/seeds.exs       dados de demonstração
    └── test/                     testes ExUnit
```

## Requisitos

| Ferramenta | Versão sugerida |
|---|---|
| Elixir / Erlang | Elixir 1.15+ com OTP 25+ |
| Phoenix (gerador) | `mix archive.install hex phx_new` |
| PostgreSQL | 14+ (anote a senha do usuário `postgres` na instalação) |
| Compilador C | necessário para o `bcrypt_elixir` (veja *Problemas comuns*) |

## Instalação e execução (Windows / PowerShell)

### 1. Banco de dados
Instale o PostgreSQL e confirme que está rodando: `psql --version`.
Se preferir Docker:
```powershell
docker run --name jukeboxd-db -e POSTGRES_PASSWORD=postgres -p 5432:5432 -d postgres:16
```

### 2. Back-end
Primeira vez? Siga antes o passo a passo de `backend/SETUP_BACKEND.md` (gera o esqueleto do Phoenix e aplica 3 pequenos ajustes). Depois:
```powershell
cd backend
mix deps.get
mix ecto.setup        # cria o banco, roda as migrations e aplica as seeds
mix phx.server        # API em http://localhost:4000
```
Teste: abra `http://localhost:4000/api/health` — deve responder `{"status":"ok","database":"up"}`.

Usuário de demonstração (criado pelas seeds): `marina.a@jukeboxd.dev` / `senha123`.

### 3. Front-end
Sirva a raiz do repositório com qualquer servidor estático (não abra o HTML com duplo clique):
```powershell
python -m http.server 5500      # ou use a extensão Live Server do VS Code
```
Acesse `http://localhost:5500`. A origem do front precisa estar na lista do CORS (`backend/lib/jukeboxd_web/endpoint.ex`).

### 4. Testes
```powershell
cd backend
mix test
```

## Configuração

| O quê | Onde |
|---|---|
| Usuário/senha do Postgres (dev) | `backend/config/dev.exs` |
| Usuário/senha do Postgres (testes) | `backend/config/test.exs` |
| Origens permitidas pelo CORS | `backend/lib/jukeboxd_web/endpoint.ex` |
| URL da API usada pelo front | `window.JUKEBOXD_API_BASE` (padrão `http://localhost:4000/api`) em `js/api.js` |
| Produção | variáveis `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST` (`config/runtime.exs`) |

## Como front e back conversam

1. O front chama a API com `fetch` (ver `js/api.js`), sempre em JSON.
2. No login/cadastro a API devolve `{ token, user }`; o front guarda o token e o envia em
   `Authorization: Bearer <token>`. O token é assinado com `Phoenix.Token` e vale 30 dias.
3. Erros de validação voltam como **422** `{ "errors": { "campo": ["mensagem"] } }`;
   os demais como `{ "error": "mensagem" }` (401, 403, 404).
4. Rotas públicas (catálogo, resenhas, perfis) funcionam sem login; escrever (nota, resenha,
   favorito, diário) exige token.

## Endpoints implementados

Públicos
```
GET  /api/health
POST /api/auth/register          {name, handle, email, password}
POST /api/auth/login             {email, password}
GET  /api/genres
GET  /api/albums                 ?q= &genre= &sort=rating|year|popular|title &page= &limit=
GET  /api/albums/:id             (com login inclui userRating e favorited)
GET  /api/albums/:id/tracks
GET  /api/albums/:id/related
GET  /api/albums/:id/reviews
GET  /api/artists                ?q=
GET  /api/artists/:id
GET  /api/users/:handle          (+ /diary  /reviews  /favorites)
```
Exigem login
```
GET    /api/auth/me
PATCH  /api/me                         {name, handle, bio, avatarUrl}
PUT    /api/albums/:id/rating          {value: 0.5 a 5, de meio em meio}
DELETE /api/albums/:id/rating
POST   /api/albums/:id/reviews         {body}
PATCH  /api/reviews/:id                {body}
DELETE /api/reviews/:id
PUT    /api/albums/:id/favorite
DELETE /api/albums/:id/favorite
POST   /api/diary                      {albumId, listenedOn?, note?}
DELETE /api/diary/:id
```

## Regras de negócio já implementadas

* Cadastro: e-mail e handle únicos e normalizados (minúsculas, handle sem `@`), senha de 6 a 72 caracteres, hash bcrypt.
* Uma nota e uma resenha por usuário e álbum; a média e a contagem do álbum são recalculadas na mesma transação.
* Só o autor edita ou apaga a própria resenha (403 caso contrário).
* Favoritar é idempotente; o diário permite reescutas do mesmo álbum.

## Ainda não implementado (próximas etapas)

Listas (CRUD, curtir, seguir), seguidores e feed de atividades, estatísticas e exportação anual,
recomendações e integração com o MusicBrainz. As páginas correspondentes do front ainda usam `js/data.js`.

## Problemas comuns no Windows

* **`bcrypt_elixir` não compila** (erro com `nmake`/`make`/`cl`): instale o *Visual Studio Build Tools*
  com a carga "Desenvolvimento para desktop com C++" e rode `mix deps.compile` no
  *x64 Native Tools Command Prompt for VS*. Alternativa: usar `pbkdf2_elixir` (Elixir puro) trocando
  `Bcrypt.hash_pwd_salt/1`, `Bcrypt.verify_pass/2` e `Bcrypt.no_user_verify/0` por
  `Pbkdf2.hash_pwd_salt/1`, `Pbkdf2.verify_pass/2` e `Pbkdf2.no_user_verify/0`.
* **`password authentication failed for user "postgres"`**: ajuste `username`/`password` em `config/dev.exs` e `config/test.exs`.
* **Erro de CORS no navegador**: a origem exata (ex.: `http://127.0.0.1:5500`) precisa estar na lista do `endpoint.ex`.
* **`curl` no PowerShell** é um alias; use `Invoke-RestMethod http://localhost:4000/api/health` ou `curl.exe`.

# Jukeboxd

Aplicação social para descoberta e avaliação de música, com frontend HTML/CSS/JavaScript e backend Elixir/Phoenix, PostgreSQL e Ecto.

**Site no ar:** https://jukeboxd-zumb.onrender.com (conta de teste: `marina.a@jukeboxd.dev` / `senha123`). No plano gratuito o primeiro acesso depois de um tempo parado leva cerca de 1 minuto.

## Executar localmente

Consulte [`backend/SETUP_BACKEND.md`](backend/SETUP_BACKEND.md) para preparar PostgreSQL, instalar dependências, executar migrações e iniciar o servidor. O Phoenix serve a interface e a API na mesma origem. Depois de iniciar, abra `http://localhost:4000/index.html`.

## Estado e próximos passos

As telas principais (início, busca, álbum, faixa, artista, perfil, listas, estatísticas, login e cadastro) leem e gravam pela API Phoenix; não há mais dados fictícios nas páginas. O checklist atualizado, revisado contra as rotas e os scripts atuais, está em [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md).

## Estrutura

- `backend/` — aplicação Phoenix, API, banco, migrações, seeds e arquivos estáticos servidos localmente.
- `html/`, `css/`, `js/`, `images/` — **fonte editável** do frontend. As páginas usam caminhos relativos à raiz (`css/main.css`, `js/api.js`), sem `../`.
- `backend/priv/static/` — cópia servida pelo Phoenix. **Não edite à mão:** depois de alterar `html/`, `css/`, `js/` ou `images/`, rode a partir da raiz do projeto. No Windows (PowerShell):

```powershell
powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1          # sincroniza
powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1 -Check   # só verifica (código de saída 1 se houver diferença)
```

No macOS ou Linux:

```sh
sh scripts/sync-static.sh          # sincroniza
sh scripts/sync-static.sh --check  # só verifica
```

A CI (`.github/workflows/ci.yml`) roda a cada push: `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix test` com PostgreSQL e a verificação de sincronia de `priv/static`.

## Publicar no Render

O deploy segue o modelo das aulas (GitHub com autodeploy no Render), usando Docker e o blueprint `render.yaml`:

1. Em [render.com](https://render.com), clique em **New > Blueprint** e escolha este repositório e a branch.
2. O Render cria o serviço web `jukeboxd` (plano gratuito). Como o plano gratuito permite um só Postgres por conta, o `render.yaml` usa o servidor `hello-db` que já existia na conta e cria nele o banco `jukeboxd`; para usar outro servidor, troque o nome em `fromDatabase`. `DATABASE_URL`, `SECRET_KEY_BASE` e `MUSICBRAINZ_CONTACT` já vêm configurados.
3. A cada deploy o container roda as migrações, carrega os dados de demonstração (só na primeira vez) e sobe o servidor. Cada push na branch gera um deploy novo.

No plano gratuito o serviço dorme após 15 minutos sem acesso e leva cerca de 1 minuto para acordar. O PostgreSQL gratuito do Render expira 30 dias depois de criado. Os avatares ficam no banco (tabela `avatars`) porque o disco do serviço é apagado a cada deploy.

Para testar o release de produção localmente: `cd backend && MIX_ENV=prod mix release`, depois `_build/prod/rel/jukeboxd/bin/migrate` e `_build/prod/rel/jukeboxd/bin/server` com `DATABASE_URL`, `SECRET_KEY_BASE` e `MUSICBRAINZ_CONTACT` definidos.

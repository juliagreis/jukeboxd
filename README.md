# Jukeboxd

Site para avaliar álbuns e faixas, escrever resenhas, manter um diário de escutas e montar listas. O front-end é HTML, CSS e JavaScript sem framework; o back-end é uma API JSON em Elixir com Phoenix e PostgreSQL.

Site no ar: https://jukeboxd-zumb.onrender.com
Conta de teste: `marina.a@jukeboxd.dev`, senha `senha123`

O Render gratuito desliga o servidor quando fica parado, então o primeiro acesso pode levar cerca de um minuto.

## O que dá para fazer

- Criar conta, entrar, editar o perfil e trocar a foto.
- Buscar álbuns, artistas, faixas, pessoas e listas. O que ainda não está no banco é importado do MusicBrainz na hora da busca, e as capas vêm do Cover Art Archive ou, quando falta, da Deezer.
- Dar nota de meia em meia estrela, escrever resenhas, curtir e comentar, favoritar e registrar escutas no diário.
- Seguir pessoas, ver o que elas avaliaram no início, receber notificações e ver a compatibilidade de gosto com outro perfil.
- Montar listas públicas ou privadas, reordenar, curtir e seguir listas de outras pessoas.
- Ver as estatísticas do ano e baixar ou compartilhar uma imagem com o resumo.
- Receber recomendações a partir das próprias notas e, se quiser, conectar o Spotify para avaliar o que ouviu por lá.

Ficaram de fora: recuperação de senha, confirmação de e-mail, denúncia e bloqueio de usuários e fotos de artistas (o MusicBrainz não tem).

## Rodar no computador

Precisa de Elixir 1.18, PostgreSQL com o usuário `postgres` e senha `postgres` (ou ajuste `backend/config/dev.exs`) e Node.js para os testes de navegador.

```sh
cd backend
mix setup        # dependências, banco, migrações e dados de exemplo
mix phx.server
```

Abra http://localhost:4000. O Phoenix serve o site e a API na mesma origem. A conta de teste acima também existe localmente, junto com outras quatro (`theo.f`, `bia.n`, `cae.r` e `sol.a`, todas `@jukeboxd.dev` com a mesma senha).

Os arquivos que você edita ficam em `html/`, `css/`, `js/` e `images/`. O Phoenix serve uma cópia deles em `backend/priv/static`, então depois de mexer rode na raiz:

```sh
sh scripts/sync-static.sh          # no Windows: powershell -File scripts/sync-static.ps1
sh scripts/sync-static.sh --check  # só confere se a cópia está em dia
```

## Testes

```sh
cd backend
mix test                  # ExUnit: contextos e rotas da API
mix credo --strict        # análise estática
cd ..
npm install
npx playwright install chromium
npm run test:e2e              # telas no navegador, com a API simulada
npm run test:e2e:integracao   # telas com o Phoenix e o banco de verdade
```

Os testes do back-end cobrem cadastro e login, permissões, limite de requisições, notas, resenhas, diário, listas, seguidores, notificações, estatísticas, busca, importação do MusicBrainz, capas da Deezer, recomendações e Spotify. As APIs externas são trocadas por mocks (Mox), então tudo roda sem internet. A suíte de integração precisa do banco criado com `mix setup` e sobe o Phoenix sozinha.

A CI do GitHub roda formatação, compilação sem avisos, Credo, os testes do back-end e as duas suítes do Playwright a cada push e pull request.

## Organização do código

- `backend/lib/jukeboxd/`: regras de negócio, separadas por assunto (`Accounts`, `Catalog`, `Library`, `Reviews`, `Social`, `Lists`), e os clientes do MusicBrainz, da Deezer e do Spotify.
- `backend/lib/jukeboxd_web/`: rotas, plugs (sessão, CSRF, login obrigatório, limite de requisições), controllers e `Serializers`, que monta o JSON.
- `js/api.js` concentra as chamadas à API; `js/main.js` tem o que todas as páginas usam; cada página tem o seu arquivo.
- `tests/e2e/`: testes do Playwright. `backend/test/`: testes do ExUnit.

## Variáveis de ambiente em produção

`DATABASE_URL` e `SECRET_KEY_BASE` são obrigatórias. `MUSICBRAINZ_CONTACT` identifica o site nas chamadas ao MusicBrainz. `SPOTIFY_CLIENT_ID` e `SPOTIFY_CLIENT_SECRET` são opcionais; sem elas o botão do Spotify não aparece.

Para o Spotify funcionar, as Redirect URIs cadastradas no painel do Spotify precisam ser `https://jukeboxd-zumb.onrender.com/api/spotify/callback` e `http://127.0.0.1:4000/api/spotify/callback`. Localmente, abra o site por `127.0.0.1`, não por `localhost`. Em modo de desenvolvimento, o Spotify só aceita as contas cadastradas no painel, até cinco.

## Deploy

O `render.yaml` descreve o serviço no Render, construído pelo `backend/Dockerfile`. Para recriar: em render.com, New > Blueprint e escolha este repositório. A cada deploy o container roda as migrações, carrega os dados de exemplo se o banco estiver vazio e sobe o servidor. Fotos de perfil e capas de lista ficam no PostgreSQL, porque o disco do container não persiste.

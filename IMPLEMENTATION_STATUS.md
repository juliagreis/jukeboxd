# Jukeboxd — Estado de implementação

Resumo do estado atual da aplicação na branch `main`.

## Funcionalidades implementadas

- **Contas e autenticação:** cadastro, login, logout, sessão por cookie (`HttpOnly`, `SameSite=Lax`, `secure` em produção), proteção CSRF via `/api/csrf`, limite de tentativas por IP e e-mail (Hammer), edição de perfil e upload de avatar salvo no PostgreSQL (`/uploads/avatars/:id.:ext`). Senhas com PBKDF2 (`pbkdf2_elixir`, mínimo de 8 caracteres).
- **Catálogo e MusicBrainz:** artistas, álbuns, faixas, gêneros, busca paginada (álbuns, faixas, artistas, usuários e listas) com ordenação por relevância, nota ou ano. A primeira página de cada termo novo consulta o MusicBrainz (cache de 24h via Cachex) e importa álbuns, faixas e gêneros automaticamente; atualização periódica via Oban (`RefreshCatalogWorker`).
- **Avaliações e diário:** notas de meia estrela (1–10) para álbuns e faixas com recálculo transacional da média, resenhas (criar, editar, apagar), curtidas e comentários em resenhas, favoritos e diário de escutas.
- **Social e listas:** seguir/deixar de seguir usuários, sugestões, feed de atividades, listas públicas e privadas com reordenação de itens, curtidas e seguidores.
- **Estatísticas e recomendações:** resumo pessoal por ano, gráficos no navegador, exportação em CSV e PNG, e recomendações heurísticas por gênero e popularidade.
- **Frontend:** telas em `html/`, `css/` e `js/` integradas à API JSON, sincronizadas com `backend/priv/static/` via `scripts/sync-static.sh` ou `scripts/sync-static.ps1`.
- **CI e deploy:** GitHub Actions (`.github/workflows/ci.yml`) com checagem de formatação, compilação sem avisos, testes com PostgreSQL e sincronia de arquivos estáticos; deploy publicado no Render (`render.yaml` e `backend/Dockerfile`).

## Próximos passos (F3)

- Suíte de testes end-to-end com Playwright cobrindo os fluxos principais (cadastro, login, busca, álbum, perfil, listas e estatísticas).
- Expansão dos testes unitários e de contexto em ExUnit (`Catalog`, `Library`, `Lists` e `Reviews`).

## Fora do escopo atual (trabalho futuro)

- Recuperação de senha e confirmação de e-mail (dependem de provedor de e-mail transacional).
- Moderação de conteúdo (denúncias e bloqueio de usuários) e exportação/exclusão completa de dados (LGPD).
- Imagens de artistas via fonte externa (MusicBrainz não fornece fotos de artistas).
- Métricas extras de estatísticas (tempo total de reprodução e sequências de dias).

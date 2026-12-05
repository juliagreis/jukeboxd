# Jukeboxd — Guia de implementação do backend

*Elixir, Phoenix e PostgreSQL. Baseado nas telas e nos dados do front-end entregue (`js/data.js`).*

## 1. Arquitetura e setup inicial

Decisões de base:

- API JSON REST em Phoenix, sem HTML nem LiveView, com prefixo `/api`.
- Front estático servido pelo próprio Phoenix (`priv/static`) no início. Mesma origem simplifica cookie de sessão e CSRF. Se for hospedado separado, configure CORS.
- PostgreSQL com Ecto. Chaves primárias em UUID (`binary_id`).
- Catálogo musical vem do MusicBrainz, com cache local no banco.
- Tarefas assíncronas com Oban (sincronização de catálogo, recomendações, exportação anual).

Checklist de setup:

- [ ] `mix phx.new jukeboxd --database postgres --no-html --no-assets --no-mailer`
- [ ] Dependências: `bcrypt_elixir`, `cors_plug`, `req`, `oban`, `cachex`, `hammer` (rate limit), `waffle` ou `ex_aws_s3` (upload de avatar), `ex_machina` e `mox` (testes), `credo`.
- [ ] Extensões do Postgres: `citext`, `pg_trgm`, `unaccent`.
- [ ] Rota `GET /api/health` para healthcheck.
- [ ] Pipeline `:api` com `accepts ["json"]`, sessão e proteção CSRF.
- [ ] Configurar servir `priv/static` com os arquivos do front (`index.html`, `css/`, `js/`).
- [ ] Seeds (`priv/repo/seeds.exs`) que reproduzam o conteúdo de `data.js`, para validar o front sem esforço.

## 2. Autenticação e contas

Telas: `login.html` e `register.html`. O front valida e-mail, senha (mínimo 6) e nome de usuário no padrão `^@?[a-zA-Z0-9_.]{3,20}$`.

- [ ] Contexto `Accounts` com `register_user/1`, `authenticate/2`, `get_user!/1`, `update_profile/2`.
- [ ] Senha com bcrypt: `Bcrypt.hash_pwd_salt/1` ao cadastrar, `Bcrypt.verify_pass/2` no login e `Bcrypt.no_user_verify/0` quando o e-mail não existe (evita ataque de timing).
- [ ] Nunca persistir nem logar a senha em texto puro. Campo virtual `password`, coluna `password_hash`.
- [ ] Validações no changeset iguais às do front, mais unicidade de e-mail e handle (índices únicos em colunas `citext`).
- [ ] Guardar o handle sem o `@` e devolver com ele, ou padronizar um dos dois.
- [ ] Decidir sessão: cookie de sessão do Phoenix (recomendado com front na mesma origem) ou token com `Phoenix.Token`.
- [ ] Plugs: `FetchCurrentUser` (opcional, para visitantes) e `RequireAuth` (retorna 401).
- [ ] Rate limit em login e cadastro (por IP e por e-mail).
- [ ] Mensagens de erro de login genéricas, sem revelar se o e-mail existe.
- [ ] Futuro: recuperação de senha, confirmação de e-mail, troca de senha.
- [ ] Considerar subir o mínimo de senha para 8 e ajustar o front junto.

## 3. Modelagem do banco (Ecto)

O front avalia álbuns, mas a especificação pede também músicas. Para itens que podem ser álbum ou faixa, use duas FKs opcionais (`album_id`, `track_id`) com `CHECK` garantindo que exatamente uma esteja preenchida, mais índices únicos parciais.

**Catálogo**

- `artists`: id, `mbid` (único), name, sort\_name, image\_url.
- `albums`: id, `mbid` (release-group, único), title, `artist_id`, release\_year, primary\_type, cover\_url, `rating_avg`, `ratings_count`, tracks\_count, synced\_at.
- `tracks`: id, `mbid` (recording), `album_id`, position, disc\_number, title, length\_ms.
- `genres` e `album_genres` (o front filtra por gênero).
- Se um álbum tiver vários artistas, criar `album_artists`.

**Usuários e atividade**

- `users`: id, name, handle, email, password\_hash, bio, avatar\_url, inserted\_at.
- `ratings`: id, user\_id, álbum ou faixa, `value` (smallint de 1 a 10, que representa meias estrelas; o front hoje permite 1 a 5 inteiras, mas exibe 4.5). Único por usuário e item.
- `reviews`: id, user\_id, álbum ou faixa, body, inserted\_at, deleted\_at (soft delete). A nota exibida vem de `ratings`.
- `review_likes` e `review_comments` (o front mostra «Curtir» e «Responder»).
- `diary_entries`: id, user\_id, álbum ou faixa, `listened_on` (date), note. Permitir várias entradas do mesmo item (reescuta).
- `favorites`: user\_id, álbum ou faixa, único.
- `follows`: follower\_id, followee\_id, único, `CHECK` follower diferente de followee.

**Listas**

- `lists`: id, user\_id, title, description, is\_public, kind (personalizada ou temática), ranked (boolean), likes\_count, items\_count.
- `list_items`: id, list\_id, álbum ou faixa, position, note. Único por lista e item.
- `list_likes` e `list_follows` (seguir listas de outros usuários é requisito; o front hoje só tem curtir).

**Feed**

- `activities`: id, actor\_id, verb (`rated`, `reviewed`, `favorited`, `created_list`, `logged`, `followed`), target (tipo e id), metadata (`jsonb`), inserted\_at. O front renderiza hoje review, rating, list e favorite.

**Índices importantes**

- [ ] GIN com `pg_trgm` em título e nome de artista para busca tolerante, combinado com `unaccent`.
- [ ] `(user_id, listened_on)` em `diary_entries`.
- [ ] `(actor_id, inserted_at DESC)` em `activities`.
- [ ] `(album_id)` em ratings e reviews.
- [ ] `(follower_id)` e `(followee_id)` em follows.

## 4. Integração com o MusicBrainz

- [ ] Módulo cliente `Jukeboxd.MusicBrainz` definido como behaviour (permite mock com Mox).
- [ ] Enviar header `User-Agent` identificando o app e um contato, como a política da API exige.
- [ ] Respeitar o limite de cerca de 1 requisição por segundo: fila única com intervalo (Oban com concorrência 1, ou GenServer) e retry com backoff em 503.
- [ ] Endpoints usados: busca de `release-group`, `artist` e `recording`; lookup de `release-group` com `inc=artist-credits+genres+releases`; lookup de `release` com `inc=recordings` para a lista de faixas.
- [ ] Estratégia: buscar primeiro no banco local; se faltar, consultar o MusicBrainz e gravar (upsert por `mbid`). Nunca chamar o MusicBrainz a cada requisição do usuário.
- [ ] Capas: o MusicBrainz não hospeda imagens. Usar o Cover Art Archive (`coverartarchive.org/release-group/{mbid}/front-500`), com imagem padrão quando não existir.
- [ ] Imagem de artista não existe no MusicBrainz. Decidir entre Wikidata/Wikimedia, avatar gerado ou ocultar.
- [ ] Converter durações (milissegundos) para o formato `3:12` no serializer.
- [ ] Cache (Cachex) para buscas frequentes e job Oban periódico para atualizar registros antigos (`synced_at`).
- [ ] Verificar a licença: os dados centrais são abertos, mas dados complementares (como tags) podem ter licença com restrição comercial. Confirmar antes de lançar.
- [ ] Se o volume crescer, avaliar um espelho próprio do MusicBrainz.

## 5. API REST por tela

Convenções: JSON em `camelCase` (o front usa `artistId`, `ratingsCount`, `albumIds`; converta no serializer ou ajuste o front); paginação por cursor; erros de validação em 422 no formato `{errors: {campo: [mensagens]}}`; 401 sem login, 403 sem permissão, 404 inexistente.

**Autenticação**

| Método | Rota | Função |
| --- | --- | --- |
| POST | `/api/auth/register` | Cadastro |
| POST | `/api/auth/login` | Login |
| DELETE | `/api/auth/logout` | Logout |
| GET | `/api/auth/me` | Usuário atual (usado pelo nav) |

**Início (`index.html`)**

| Método | Rota | Função |
| --- | --- | --- |
| GET | `/api/feed` | Atividades de quem o usuário segue |
| GET | `/api/albums?sort=popular&period=week` | Em alta esta semana |
| GET | `/api/albums?sort=recent` | Lançamentos recentes |
| GET | `/api/recommendations` | Recomendado para você |
| GET | `/api/users/suggestions` | Quem seguir |

**Busca (`search.html`)**

| Método | Rota | Função |
| --- | --- | --- |
| GET | `/api/search?q=&type=&genre=&sort=&cursor=` | `type` = albums, songs, artists, users ou lists; `sort` = relevance, rating ou year |
| GET | `/api/genres` | Chips de gênero |

**Álbum e música (`album.html`)**

| Método | Rota | Função |
| --- | --- | --- |
| GET | `/api/albums/:id` | Dados, nota média, contagens e nota do usuário logado |
| GET | `/api/albums/:id/tracks` | Faixas |
| GET | `/api/albums/:id/reviews` | Resenhas paginadas |
| GET | `/api/albums/:id/related` | Mais do artista e «quem também ouviu» |
| PUT / DELETE | `/api/albums/:id/rating` | Criar, alterar ou remover nota |
| POST | `/api/albums/:id/reviews` | Publicar resenha |
| PATCH / DELETE | `/api/reviews/:id` | Editar ou apagar a própria resenha |
| PUT / DELETE | `/api/reviews/:id/like` | Curtir resenha |
| POST | `/api/reviews/:id/comments` | Responder |
| PUT / DELETE | `/api/albums/:id/favorite` | Favoritar |
| POST | `/api/diary` | Registrar escuta |
| GET | `/api/artists/:id` | Página de artista |
| GET | `/api/tracks/:id` | Mesmas operações de rating, review e favorito para faixas |

**Perfil (`profile.html`)**

| Método | Rota | Função |
| --- | --- | --- |
| GET | `/api/users/:handle` | Cabeçalho do perfil e contadores |
| GET | `/api/users/:handle/diary` | Diário |
| GET | `/api/users/:handle/reviews` | Resenhas |
| GET | `/api/users/:handle/favorites` | Favoritos |
| GET | `/api/users/:handle/lists` | Listas |
| PUT / DELETE | `/api/users/:handle/follow` | Seguir e deixar de seguir |
| GET | `/api/users/:handle/followers` e `/following` | Listas de conexões |
| PATCH | `/api/me` | Editar nome, bio e handle |
| POST | `/api/me/avatar` | Upload de avatar |

**Listas (`lists.html`, `list-detail.html`)**

| Método | Rota | Função |
| --- | --- | --- |
| GET | `/api/lists?filter=all\|mine\|popular` | Listagem |
| POST | `/api/lists` | Criar |
| GET | `/api/lists/:id` | Detalhe com itens ordenados |
| PATCH / DELETE | `/api/lists/:id` | Editar ou apagar (só o dono) |
| POST | `/api/lists/:id/items` | Adicionar álbum ou faixa |
| DELETE | `/api/lists/:id/items/:item_id` | Remover item |
| PUT | `/api/lists/:id/items/order` | Reordenar |
| PUT / DELETE | `/api/lists/:id/like` | Curtir |
| PUT / DELETE | `/api/lists/:id/follow` | Seguir lista |

**Estatísticas (`stats.html`)**

| Método | Rota | Função |
| --- | --- | --- |
| GET | `/api/me/stats?year=2026` | Totais, escutas por mês, gêneros, tops |
| GET | `/api/me/stats/years` | Anos disponíveis para o seletor |
| POST | `/api/me/stats/export?year=` | Dispara a exportação anual |
| GET | `/api/me/exports/:id` | Status e link do arquivo gerado |

## 6. Contextos Phoenix

- [ ] `Accounts`: usuários, autenticação, perfil.
- [ ] `Catalog`: artistas, álbuns, faixas, gêneros, busca e sincronização com o MusicBrainz.
- [ ] `Reviews`: notas, resenhas, curtidas e comentários.
- [ ] `Diary`: registros de escuta e favoritos.
- [ ] `Social`: follows e geração de atividades.
- [ ] `Feed`: composição do feed.
- [ ] `Lists`: listas, itens, ordenação, curtidas e seguidores.
- [ ] `Stats`: agregações e exportação.
- [ ] `Recommendations`: sugestões de álbuns e de usuários.

* Controllers finos, regra de negócio nos contextos, e módulos de serialização (`*JSON`) para o formato que o front espera.

## 7. Regras de negócio a definir e implementar

- [ ] **Nota**: um valor por usuário e item (upsert). Recalcular `rating_avg` e `ratings_count` do álbum na mesma transação (`Ecto.Multi`) ou por job.
- [ ] **Resenha**: decidir se é uma por usuário e item ou várias. Limite de tamanho (por exemplo 5000 caracteres). Apagar com soft delete.
- [ ] **Favoritos**: idempotentes (`PUT` repetido não gera erro nem duplicata).
- [ ] **Diário**: registrar uma escuta gera atividade e permite repetir o mesmo item em datas diferentes.
- [ ] **Follow**: não seguir a si mesmo, idempotente, contadores corretos.
- [ ] **Listas**: só o dono edita; listas privadas não aparecem para outros nem na busca; limite de itens; reordenação atômica.
- [ ] **Feed**: atividades dos usuários seguidos, mais recentes primeiro. Começar calculando na leitura; se escalar, migrar para pré-cálculo.
- [ ] **Atividades**: criadas dentro do mesmo fluxo que o evento (nota, resenha, favorito, nova lista) e removidas quando o evento é desfeito.
- [ ] **«Em alta esta semana»**: definir o critério (por exemplo, mais notas e escutas nos últimos 7 dias).
- [ ] **Definição de «escutas»**: o front mostra 1.284 escutas em um ano, número que um diário manual raramente atinge. Decidir se o registro será por faixa ou se haverá importação futura (Last.fm, Spotify) e calcular as estatísticas conforme essa decisão.

## 8. Estatísticas, exportação e recomendações

**Estatísticas** (todas calculadas a partir de `diary_entries`, `ratings`, `albums` e `genres`):

- [ ] Totais do ano: escutas, álbuns e artistas distintos, nota média dada.
- [ ] Escutas por mês com `date_trunc('month', listened_on)`, preenchendo meses sem dados com zero (o gráfico espera 12 barras).
- [ ] Percentual por gênero e tops (álbuns, artistas e melhores notas do usuário).
- [ ] Cache por usuário e ano, invalidado quando o diário muda.

**Exportação anual**

- [ ] Job Oban que renderiza o resumo em imagem ou PDF (por exemplo, template HTML renderizado com `ChromicPDF`), salva em storage e devolve um link com validade.

**Recomendações** (evoluir em etapas)

- [ ] Etapa 1: por afinidade de gênero e artista, a partir dos itens bem avaliados e favoritos, excluindo o que o usuário já ouviu; para usuários novos, usar os mais populares.
- [ ] Etapa 2: filtragem colaborativa em SQL («quem avaliou bem X também avaliou bem Y»).
- [ ] Etapa 3: pré-calcular em job periódico e gravar em tabela de recomendações.
- [ ] «Quem seguir»: amigos de amigos e gostos parecidos.

## 9. Segurança e privacidade

- [ ] CORS restrito às origens do front (se não for mesma origem). Cookies com `SameSite`, `Secure` e `HttpOnly`.
- [ ] Proteção CSRF nas rotas que alteram estado.
- [ ] Rate limiting em login, cadastro, busca e publicação de resenhas.
- [ ] Autorização explícita por recurso (editar a própria resenha ou lista, ver listas privadas).
- [ ] Validação de tudo por changeset, com tamanhos máximos.
- [ ] Cuidado com `fragment/1` do Ecto: nunca interpolar entrada do usuário em SQL.
- [ ] **XSS**: o front atual monta HTML com template strings e `innerHTML`, inclusive com texto de resenhas, nomes e títulos de listas. Antes de ir ao ar, escapar esses valores no front (ou usar `textContent`) e aplicar limite e sanitização no backend.
- [ ] Upload de avatar: validar tipo, tamanho e reprocessar a imagem.
- [ ] Moderação básica: denunciar conteúdo, ocultar resenha, bloquear usuário.
- [ ] LGPD: endpoint para exportar e excluir os dados do usuário, e texto de privacidade.
- [ ] Segredos por variável de ambiente, HTTPS obrigatório em produção.

## 10. Ajustes necessários no front-end

O front funciona com dados fictícios. Para plugar o backend:

- [ ] Criar `js/api.js`: wrapper de `fetch` com `credentials: 'include'`, tratamento de 401 (redirecionar ao login) e erros 422 (mostrar nos campos).
- [ ] Substituir `DB.*` e os helpers de `data.js` por chamadas à API, mantendo os renderizadores de `main.js`.
- [ ] Estados de carregando, vazio e erro (hoje não existem) e paginação ou «carregar mais».
- [ ] Estado de autenticação: o nav precisa mostrar «Entrar» para visitante e menu com perfil e **sair** para logado (logout não existe hoje). Proteger telas que exigem login (estatísticas, avaliar, criar lista).
- [ ] `album.js` gera estrelas aleatórias por faixa com `Math.random()`. Remover ou trocar por notas reais de faixa.
- [ ] Substituir o `prompt()` de «Nova lista» e o toast de «Adicionar à lista» por um modal real que escolha a lista.
- [ ] Telas e controles que ainda faltam: editar perfil e avatar, editar e apagar resenha, editar, apagar e reordenar lista, botão de seguir lista, curtir e comentar no feed (hoje só texto), seguidores e seguindo, página de artista (hoje o link leva à busca), página de faixa, recuperar senha.
- [ ] O seletor de ano e o botão de exportar da página de estatísticas hoje só mostram toast; ligar aos endpoints.
- [ ] Converter nomes de campos se a API devolver `snake_case`.

## 11. Infraestrutura, observabilidade e testes

- [ ] Variáveis de ambiente: `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST`, contato do MusicBrainz, credenciais de storage.
- [ ] Release com `mix release` e Dockerfile; migrações rodando no deploy via módulo de release.
- [ ] Storage S3 compatível para avatares e exportações, com CDN.
- [ ] Backups automáticos do Postgres e pool de conexões dimensionado.
- [ ] Telemetry, logs estruturados e rastreio de erros (Sentry ou similar).
- [ ] CI: `mix format --check-formatted`, `mix credo`, `mix test`.
- [ ] Testes: `DataCase` e `ConnCase`, fábricas com ExMachina, Mox para o cliente do MusicBrainz. Cobrir autenticação, autorização, cálculo de média de notas, feed, listas e estatísticas.

## 12. Roadmap sugerido

1. **Fundação**: projeto, banco, CORS, healthcheck, usuários e autenticação. Pronto quando login e cadastro do front funcionam de ponta a ponta.
2. **Catálogo**: cliente MusicBrainz, artistas, álbuns, faixas, capas e busca. Pronto quando busca e `album.html` mostram dados reais.
3. **Avaliação**: notas, resenhas, favoritos e diário, com médias agregadas. Pronto quando é possível avaliar e resenhar de verdade.
4. **Social**: follows, atividades e feed. Pronto quando a home mostra o feed de quem o usuário segue.
5. **Listas**: CRUD, itens, ordenação, curtir e seguir. Pronto quando `lists.html` e `list-detail.html` são totalmente funcionais.
6. **Estatísticas e exportação**: agregações, cache e job de exportação.
7. **Recomendações**: etapa 1, depois evoluir.
8. **Endurecimento e deploy**: segurança, moderação, LGPD, observabilidade e produção.

## 13. Checklist final de aceite

- [ ] Todas as telas funcionam sem `data.js`.
- [ ] Visitante navega em catálogo, perfis e listas públicas; ações de escrita exigem login.
- [ ] Nenhuma senha ou segredo em texto puro, em log ou no repositório.
- [ ] Buscas respondem rápido com os índices trigram e cache.
- [ ] Limites de uso do MusicBrainz respeitados e identificação enviada.
- [ ] Escape de HTML aplicado em todo conteúdo gerado por usuários.
- [ ] Testes e CI verdes, backups e monitoramento ativos.

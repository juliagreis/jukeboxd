# Jukeboxd — estado de implementação

Atualizado em 06/12/2026, na branch `rafael`, que parte da branch `julia` (último trabalho da Júlia e da Katrine) e ainda não foi mesclada na `main`.

Legenda: `[x]` implementado · `[~]` em andamento (código pronto, falta configuração, verificação ou decisão) · `[ ]` a fazer.

## Resumo

O site funciona de ponta a ponta com banco real: login, cadastro, busca (inclusive álbuns novos vindos do MusicBrainz), nota, resenha, favorito, diário, listas, perfil com avatar, feed e estatísticas. Tudo continua salvo depois de recarregar a página. O problema de persistência era das notas e está corrigido (detalhes abaixo). O site está publicado no Render: https://jukeboxd-zumb.onrender.com (mesmo teste de navegador passou lá).

## Como testar a branch `rafael`

```sh
git fetch origin
git checkout rafael
cd backend
mix deps.get      # obrigatório: _build/ e deps/ saíram do git e serão apagados na troca de branch
mix ecto.migrate  # cria a tabela de avatares
mix run priv/repo/seeds.exs
mix phx.server
```

Abra `http://localhost:4000` e entre com `marina.a@jukeboxd.dev` / `senha123`. Para recomeçar o banco do zero: `mix ecto.reset`.

## O que falta

1. Revisar a branch `rafael` e mesclar na `main` (pelo pull request).
2. O banco no Render fica num servidor Postgres gratuito da conta do Rafael, que expira por volta de 20/12/2026. Se o site precisar ficar no ar depois disso, é preciso recriar o banco (ou pagar o plano).
3. Decidir se entram no escopo: recuperação de senha e confirmação de e-mail (precisam de um provedor de e-mail), moderação, exportação e exclusão de dados (LGPD), imagem de artista e métricas extras de estatística. A sugestão é deixar fora e citar como trabalho futuro.

## Rodada de 06/12/2026 (persistência, MusicBrainz e deploy)

Verificado de verdade: `mix test` (32 testes, 0 falhas), `mix compile --warnings-as-errors`, `mix format --check-formatted`, seed em banco vazio, release de produção (`MIX_ENV=prod mix release`) com migração e seed, e um teste de navegador (Chrome, Playwright) contra o release de produção com PostgreSQL real: login, nota, favorito, resenha, recarregar e conferir que tudo persistiu, busca nova no MusicBrainz abrindo o álbum com faixas, lista privada que vira pública na edição, troca de avatar e cadastro. Nenhum erro de console ou de rede.

Uma segunda bateria de testes de navegador (22 cenários) cobre o resto do site: senha errada, e-mail repetido, senha curta, álbum inexistente, visitante sem permissão (401), seguir pessoa e ver no feed, curtir e comentar resenha, diário, faixa (nota, favorito, escuta, resenha), artista, lista (adicionar pelo álbum, reordenar, remover, curtir, seguir, privada escondida de visitante), download do CSV e do PNG, editar perfil, abas do perfil, sair e todas as páginas na largura de celular (390px). Passaram as duas baterias, no release de produção e no Render.

Bugs corrigidos:
- **Notas não eram salvas** (o "b.o na persistência"): o `avg()` do Postgres volta como `Decimal`, e `avg / 2` lançava `ArithmeticError`, desfazendo a transação inteira da nota. O mesmo quebrava `/api/me/stats` para quem tinha nota e impedia o `mix setup` de terminar a seed. Agora a consulta converte para `float` (`reviews.ex`, `library.ex`).
- **Busca no MusicBrainz nunca funcionou:** o cliente passava `query:` ao Req, que só aceita `params:`; toda busca sem resultado local dava erro 500. Faixas e gêneros de álbuns importados também não vinham.
- **Abrir um álbum importado dava erro 500** quando o gênero já existia: com id UUID, `on_conflict: :nothing` devolvia um id inexistente e a ligação álbum–gênero violava a chave estrangeira (`sync.ex`).
- **Nota pedida duas vezes:** quem dava a nota no topo do álbum e depois escrevia a resenha recebia "Escolha uma nota". As duas notas agora andam juntas.
- O cache da busca usava `ttl:`, que o Cachex 4 ignora (nunca expirava); agora usa `expire:`.

- **Página de faixa inacessível:** as faixas do álbum vinham sem `id`, então não viravam link e ninguém chegava à página da faixa (nota, resenha e favorito de faixa).
- **Botão "Sair" aparecia para visitante** (e a barra do topo estourava a tela no celular): faltava a regra CSS `[hidden] { display: none }`, e o `display` dos botões vencia o atributo `hidden`.
- **PNG das estatísticas não baixava no computador:** o botão abria a janela de compartilhamento do sistema. Agora baixa no computador e compartilha só no celular.
- **Busca estourava a largura no celular:** as abas não quebravam linha.

Melhorias:
- **Busca:** a primeira página de cada termo consulta o MusicBrainz (no máximo uma vez a cada 24h por termo), com duas consultas (texto livre e discografia oficial do artista). Ao vivo, coletâneas e bootlegs só entram se o título bater com o termo. Ordenação `relevance` implementada (antes caía na ordem alfabética): título ou artista exatos, álbuns antes de EPs e singles, mais avaliados, mais antigos.
- **Avatar no banco** (tabela `avatars`, servida em `/uploads/avatars/<id>.<ext>`), porque o disco do Render é apagado a cada deploy.
- **Placeholders locais** (`images/`) no lugar do `picsum.photos` para capa, avatar e artista sem imagem; capa que não carrega troca sozinha pelo placeholder.
- `/api/auth/me` devolve `user: null` (200) para visitantes, sem erro 401 no console de cada página.
- Diálogo "Editar lista" ganhou a caixa "Lista pública".
- **Deploy no Render** (modelo das aulas): `Dockerfile` e release gerados por `mix phx.gen.release --docker`, blueprint `render.yaml` (Postgres + web, autodeploy), migração e seed na subida do container, `SECRET_KEY_BASE` curto do Render aceito.
- **CI** no GitHub Actions: formatação, compilação sem avisos, testes com Postgres e sincronia de `priv/static`.
- `_build/` e `deps/` saíram do git (eram cerca de 6.200 arquivos gerados); `.gitignore` atualizado. Removidos `js/data.js` e a dependência `cors_plug`, que não eram usados. `scripts/sync-static.sh` para macOS e Linux.

## 1. Já implementado

**Fundação e contas**
- [x] Phoenix + Ecto + PostgreSQL, UUID, extensões `citext`, `pg_trgm` e `unaccent` (migração `000000`), `GET /api/health`, seeds, front servido do `priv/static` na mesma origem.
- [x] Cadastro, login, logout, `/api/auth/me`, edição de perfil e upload local de avatar. Senha com **PBKDF2** (`pbkdf2_elixir`), não bcrypt como o guia previa.
- [x] Sessão em cookie (`SameSite=Lax`, `HttpOnly`), CSRF via `/api/csrf`, plugs `FetchCurrentUser` e `RequireAuth`.
- [x] Limite de tentativas em login e cadastro por IP e por e-mail (Hammer).
- [x] Cookie de sessão `secure` e `force_ssl` com HSTS em produção (`config/prod.exs`; `/api/health` não está excluído do redirecionamento, ajuste se o healthcheck for por HTTP).

**Catálogo e MusicBrainz**
- [x] Artistas, álbuns, faixas, gêneros, busca (álbuns, faixas, artistas, usuários, listas) com paginação.
- [x] Cliente MusicBrainz com User-Agent, limite de chamadas, backoff, upsert por `mbid`, Cachex e job Oban de atualização (`RefreshCatalogWorker`, `synced_at` com 30 dias).

**Atividade e social**
- [x] Notas de meia estrela (1–10) para álbum e faixa, com média recalculada em transação.
- [x] Resenhas de álbum e faixa (criar, editar, apagar), curtidas e comentários.
- [x] Favoritos e diário (várias escutas do mesmo item, `(user_id, listened_on)` indexado).
- [x] Seguir, seguidores, seguindo, sugestões de quem seguir, feed com atividades.
- [x] Listas: CRUD, itens, reordenação, curtir, seguir, privadas ocultas de terceiros, limites de 100 listas por usuário e 100 itens por lista.
- [x] Estatísticas pessoais (totais, escutas por mês, gêneros, rankings, melhores notas, anos disponíveis).
- [x] Recomendações heurísticas por gênero e popularidade, com motivo exibido.

**Frontend**
- [x] Todas as telas leem e gravam pela API; `data.js` não é carregado; sessão compartilhada (`JukeboxdSessionReady`).
- [x] Estados de carregamento, erro e vazio; validação por campo e diálogos acessíveis; abas ARIA; nota por teclado.
- [x] Escape de HTML (`escapeHTML`, 64 usos) no conteúdo de usuários.
- [x] Exportação CSV e PNG da retrospectiva gerada no navegador.
- [x] Caixa de seleção em diálogos (`type: 'checkbox'` em `openDialog`).
- [x] Fonte do frontend em `html/`, `css/`, `js/`, sincronizada com `backend/priv/static/`.
- [x] Correções da revisão de 05/12: abas do perfil, avatar apagado ao editar perfil, `ErrorJSON` ausente, ano 9999 nas estatísticas, páginas servidas desatualizadas, botão "Adicionar a uma lista" sem HTML.

## 2. Prioridade 1 — necessário para considerar o produto funcional e seguro

- [x] **Rodar o backend de verdade.** Em 05/12: `mix test` com 25 testes e 0 falhas, `mix compile --force --warnings-as-errors` sem avisos e `mix format --check-formatted` limpo. `mix credo` aponta 42 sugestões de estilo (ver Prioridade 3), nenhuma é erro de execução.
- [x] **Fluxo ponta a ponta com banco real** (06/12: coberto pelo teste de navegador descrito acima; PNG e CSV das estatísticas ainda não foram baixados num navegador). Histórico: `mix setup`, `/api/health`, login, busca, avaliar, resenhar, lista, estatísticas, PNG e CSV. Em 05/12: `mix setup` ok, `/api/health` respondeu `{"status":"ok","database":"up"}` e a página inicial abre. Falta percorrer o resto do fluxo no navegador. Entre com marina.a@jukeboxd.dev e a senha senha123 e teste:

login e o menu de perfil no topo;
busca de um álbum;
dar uma nota (com o mouse e com o teclado) e escrever uma resenha;
criar uma lista, com a caixa "Lista pública" marcada e desmarcada;
enviar um avatar PNG e um arquivo grande ou de outro formato (deve dar erro claro);
abrir o perfil, ver as abas e o "Carregar mais" no diário (só aparece com mais de 30 escutas);
abrir as estatísticas e baixar o CSV e o PNG. Corrigido na rodada: `GET /` não tinha rota (agora redireciona para `/index.html`).
- [x] **Sincronizar o estático:** `scripts/sync-static.ps1` foi executado em 05/12. Removeu `js/auth (2).js`, `js/data.js` e o espelho `html/` de `priv/static`, e o `-Check` seguinte confirmou que `priv/static` está em sincronia com `html/`, `css/` e `js/`. Resta apagar à mão `js/data.js` da pasta de origem.
- [x] **Perfil:** endpoints e telas prontos. Avatar gravado no banco (tabela `avatars`); o anterior é apagado ao trocar.
- [~] **Estatísticas:** telas, CSV e PNG prontos. Falta conferir o PNG e o compartilhamento no navegador real com dados reais.
- [~] **Acessibilidade:** teclado, foco, ARIA e contraste tratados no código. Falta revisão com NVDA ou VoiceOver, zoom e contraste em todas as páginas.
- [x] **Segurança do front (XSS):** todos os `innerHTML` e templates dos 13 scripts foram auditados. Valores de usuário e da API passam por `escapeHTML`, `encodeURIComponent` ou `Number`. Correções: o fallback de capa em `albumTileHTML` agora escapa o apóstrofo (fechava a string JS do `onerror`); `m.count`, `year` e `position` passam a ser tratados como número ou texto escapado.
- [x] **Cookie seguro em produção:** já estava configurado em `config/prod.exs` (`session_secure: true` e `force_ssl`). Corrige o item que eu havia listado como pendente.
- [x] **Índices de busca:** corrigi uma conclusão minha anterior. Já existiam índices GIN trigram para `artists.name` e `albums.title`, mas sobre `immutable_unaccent(lower(...))`, expressão que as consultas `ILIKE` do app não usam. A migração `20260101000005_add_search_trigram_indexes.exs` cria índices `gin_trgm_ops` nas colunas cruas de `artists.name`, `albums.title`, `tracks.title`, `users.name` e `lists.title`. `users.handle` é `citext` e ficou de fora. A migração foi aplicada sem erro (log de 05/12, 14:34). Confirmado com `EXPLAIN` em 05/12 (com `enable_seqscan = off`): `albums`, `artists`, `tracks` e `lists` usam `Bitmap Index Scan` nos novos índices. `users.name` não foi conferido. Em tabelas pequenas o Postgres pode continuar preferindo varrer a tabela, o que é esperado.
- [x] **Limite de uso fora do login:** novo plug `ActionRateLimit` (no pipeline `:api`) limita publicação de resenhas e comentários por usuário (20/min) e `GET /api/search` por IP (60/min), com `Retry-After`. Limites em `config :jukeboxd, :action_rate_limit`; os testes usam 1000. Não compilado. Testes passando em 05/12.
- [x] **Autorização:** `authorization_test.exs` cobre 403 ao editar ou apagar resenha ou lista alheia, 404 para lista privada (outra pessoa e visitante) e 401 sem login; `action_rate_limit_test.exs` cobre o 429. Escritos, não executados. Testes executados e passando em 05/12.

## 3. Prioridade 2 — completar produto

- [ ] **Segurança de conta:** recuperação de senha, confirmação de e-mail, troca de senha. Exigem e-mail transacional, que o projeto ainda não tem (sem `--no-mailer` revertido nem provedor).
- [ ] **Moderação básica:** denunciar conteúdo, ocultar resenha, bloquear usuário. Confirmar se entra no escopo.
- [ ] **LGPD:** exportar e excluir os dados do usuário, e texto de privacidade. Confirmar se entra no escopo.
- [x] **Senha mínima de 8 caracteres:** backend (`User`, cadastro e troca de senha), `auth.js` e `register.html` (`minlength=8`, mensagem de 8 a 100) alinhados. Os testes existentes já usam `senha123`/`senha1234`. Contas criadas com 6 ou 7 caracteres continuam entrando; a regra vale só para novas senhas. Testes de backend passando em 05/12.
- [ ] **Avatar em produção:** escolher provedor (bucket), CDN e remoção de arquivos antigos. Reprocessar a imagem não foi feito (hoje só valida tipo por magic bytes e tamanho).
- [x] **MusicBrainz:** busca e importação funcionando; `MUSICBRAINZ_CONTACT` vem do `render.yaml` (página do repositório). Os dados do MusicBrainz são CC0; as capas vêm do Cover Art Archive.
- [ ] **Imagem de artista:** o MusicBrainz não fornece. Decidir entre Wikidata, avatar gerado ou ocultar.
- [x] **Paginação do perfil:** `GET /users/:handle/diary` e `/reviews` agora aceitam `page` e `limit` e devolvem `hasMore`; a aba mostra "Carregar mais" (foco vai ao primeiro item novo, mensagem para leitor de tela). Também corrigi `Pagination`, que lançava erro 500 para `?limit=5abc`, e a mescla de resenhas de álbum e faixa, que parava no 100º item. O front foi testado com API simulada; o backend e `profile_pagination_test.exs` não foram executados. Favoritos e listas do perfil continuam sem paginação. `profile_pagination_test.exs` passou em 05/12.
- [x] **Lista pública/privada:** `ListController` converte `isPublic` para `is_public` na criação e na edição, e o diálogo "Nova lista" ganhou a caixa "Lista pública" (marcada por padrão, enviada ao servidor; testado com API simulada). Testes de backend escritos, não executados. A visibilidade também pode ser trocada no diálogo de editar lista (06/12). Testes de backend passando em 05/12.
- [x] **Erro genérico** (compilado e testado em 06/12): o `FallbackController` agora devolve 502 só para falha de serviço externo (HTTP, exceção, timeout), 429 para `:rate_limited` e 500 "Ocorreu um erro inesperado" (com log) para o resto. Não compilado.
- [x] **Capa padrão externa** (06/12: trocada por `images/cover-placeholder.svg`): `albumTileHTML` usa `picsum.photos` quando o álbum não tem capa, o que faz o navegador de quem visita pedir imagens a um serviço de terceiros. Trocar por imagem local (ex.: `images/cover-placeholder.svg`).
- [ ] **Métricas extras de estatísticas** (tempo de reprodução, sequências de dias, faixas mais ouvidas): só implementar após decisão de produto sobre o que conta como "escuta".

## 4. Prioridade 3 — confiança e operação

- [~] **Testes** (06/12: 31 testes, incluindo nota e média, importação da busca, sincronização de gêneros e avatar): há `accounts_test`, `auth_controller_test`, `profile_stats_test`, `authorization_test`, `action_rate_limit_test` e `profile_pagination_test` (os quatro últimos ainda não executados). Faltam catálogo, média de notas, diário, social, feed, estatísticas e Mox para o cliente do MusicBrainz.
- [x] **CI** (06/12, sem `mix credo`, que segue com sugestões de estilo pendentes): `mix format --check-formatted`, `mix compile --warnings-as-errors`, `mix credo`, `mix test`. O `mix credo` de 05/12 achou 42 sugestões (25 de legibilidade, como `with` com um só `<-` e módulos sem `@moduledoc`, e 17 de refatoração, como funções aninhadas demais em `reviews.ex` e `lists.ex`). Para a CI passar, é preciso corrigi-las ou ajustar um `.credo.exs`.
- [x] **Deploy** (06/12: no ar em https://jukeboxd-zumb.onrender.com, com `Dockerfile` e `render.yaml`): `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST`, contato MusicBrainz, `mix release`, Dockerfile, migrações no deploy, HTTPS.
- [ ] **Backups** do Postgres e pool de conexões dimensionado (`POOL_SIZE`).
- [ ] **Observabilidade:** logs estruturados e rastreio de erros (Sentry ou similar). O Telemetry básico do Phoenix já existe.

## 5. Removido do checklist (não é necessário)

- `mix phx.new`, dependências de scaffolding e `Pipeline :api` genérico: já feitos.
- `bcrypt_elixir` e `Bcrypt.no_user_verify`: o projeto usa PBKDF2.
- `cors_plug`: front e API estão na mesma origem; a dependência foi removida em 06/12.
- `waffle` e `ex_aws_s3`: só entram quando o armazenamento de avatar for decidido (Prioridade 2).
- Exportação anual no servidor (job Oban, `ChromicPDF`, `POST /api/me/stats/export`, `GET /api/me/exports/:id`): substituída por CSV e PNG no navegador. A tabela `stats_exports` e a migração do Oban continuam no banco; o Oban segue em uso pelo job do catálogo, mas `stats_exports` pode ser removida.
- Tabela `album_artists` (vários artistas por álbum) e espelho próprio do MusicBrainz: sem necessidade hoje.
- Recomendações etapas 2 e 3 (filtragem colaborativa e pré-cálculo): fora do escopo atual; a etapa 1 está pronta.
- `Phoenix.Token` como alternativa de sessão: a sessão por cookie foi adotada.
- Cache de estatísticas por usuário e ano: adiar até haver problema medido de desempenho.

## 6. Decisões de produto pendentes

- Definição de "escuta" (diário manual por faixa ou álbum, ou importação futura) e as métricas que dependem dela.
- Fluxos de conta: confirmação de e-mail, recuperação de senha, denúncia e bloqueio, exclusão e exportação de dados.
- Fonte da imagem de artista.
- Se o app terá e-mail transacional.

## 7. Limpeza manual
- Feita em 06/12: `js/data.js` removido da fonte; `priv/static` em sincronia.

## Revisão desta rodada (05/12/2026, tarde)

- Verificado: `node --check` em todos os scripts alterados; Chrome headless contra API simulada, com os 35 testes anteriores e 7 novos (senha de 8, `isPublic` enviado, diário com "Carregar mais" e foco). Nenhuma falha.
- Confirmado por você (05/12, 14:34): o projeto compila (53 arquivos, sem avisos do nosso código) e a migração `20260101000005` rodou. Ainda não verificado: `mix format --check-formatted`, `mix test` e o fluxo no navegador com o banco real.
- Não feito de propósito: remover `cors_plug` e a tabela `stats_exports` (exigem regenerar `mix.lock` e uma migração; aguardam sua confirmação).

## Critério de conclusão

O site está pronto quando as telas principais leem e gravam pela API, o estado persiste após recarregar, os estados de erro e vazio estão tratados, os fluxos principais têm testes automáticos verdes e a Prioridade 1 está toda em `[x]`. As Prioridades 2 e 3 são marcadas conforme o escopo final.

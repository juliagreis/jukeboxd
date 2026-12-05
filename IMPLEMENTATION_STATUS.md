# Jukeboxd — estado de implementação

Este checklist descreve o estado do código em dezembro de 2026. `[~]` marca itens cuja implementação local está pronta, mas depende de configuração de produção, decisão de escopo ou verificação manual antes de ser considerada concluída de ponta a ponta.

## Situação atual

- [~] O backend compila e está configurado para servir o site na mesma origem (`http://localhost:4000`); a conexão de runtime com PostgreSQL/navegador ainda precisa ser confirmada no ambiente local do usuário.
- [x] PostgreSQL/Ecto, migrações e catálogo de demonstração.
- [x] Cadastro e login com `pbkdf2_elixir`, sessão em cookie e endpoint para consultar/logout.
- [ ] O site ainda não está completo: faltam revisão manual de acessibilidade, configuração/validação de produção, expansão de testes e definição de alguns fluxos e métricas opcionais.

## Já implementado no backend

- [x] Autenticação, cadastro, logout, usuário atual e atualização básica do perfil.
- [x] Catálogo de álbuns/artistas, faixas de um álbum, gêneros, busca e sincronização com MusicBrainz.
- [x] Avaliação e resenha de álbum; edição/exclusão de resenha; curtidas e comentários.
- [x] Avaliação de meia estrela e resenhas de faixa, incluindo edição, exclusão, curtidas e comentários.
- [x] Favoritos e diário musical para álbuns.
- [x] Listas: consulta, criação, edição, exclusão, itens, ordenação, curtidas e seguimento.
- [x] Perfis públicos, seguidores/seguindo, sugestões e feed autenticado.
- [x] Estatísticas pessoais básicas e anos disponíveis.
- [x] Proteções de sessão/CSRF e limite de tentativas de autenticação.

## Prioridade 1 — conectar as telas à API

- [x] **Início:** feed, sugestões, novos lançamentos, popularidade por escutas dos últimos sete dias e recomendações explicadas usam a API.
- [x] **Busca:** `/api/search` cobre álbuns, artistas, faixas, usuários e listas com paginação; gênero filtra álbuns e cada categoria oferece ordenações adequadas. Resultados do MusicBrainz são importados em lotes de até 100 para permitir avançar páginas localmente.
- [x] **Álbum:** detalhe, faixas, resenhas, notas de meia estrela (incluindo remoção), favorito, diário, curtidas/comentários e adicionar à lista usam a API; a nota aleatória foi removida.
- [~] **Perfil:** diário, resenhas de álbuns/faixas, favoritos, listas, seguidores/seguindo, edição de nome/handle/bio e upload local de avatar usam endpoints reais. Para produção, falta configurar armazenamento persistente/externo e política de limpeza dos arquivos.
- [x] **Listas e detalhe:** listagem, criação, edição, exclusão, adicionar/remover/reordenar itens, curtidas e seguir listas usam a API.
- [~] **Estatísticas:** `/api/me/stats` fornece totais anuais, nota média, escutas mensais, gêneros, rankings e melhores notas; CSV e imagem PNG podem ser baixados, e a imagem pode ser compartilhada em navegadores compatíveis. Métricas adicionais aguardam definição do produto.
- [x] **Sessão compartilhada:** a promessa `JukeboxdSessionReady` hidrata a sessão antes de as telas integradas decidirem se mostram ações autenticadas.
- [~] **Erros e acessibilidade:** telas integradas exibem carregamento, erros e estados vazios; faltam padronizar mensagens de validação nos formulários CRUD e revisar manualmente foco, teclado e ARIA em todos os fluxos.
- [x] **Fonte do frontend:** `html/`, `css/` e `js/` são as fontes editáveis; `scripts/sync-static.ps1` sincroniza esses arquivos para `backend/priv/static/`. As cópias de runtime continuam duplicadas porque Phoenix serve os assets do diretório `priv/static`.

## Prioridade 2 — completar produto e API

- [x] Busca por álbuns, artistas, usuários, listas e faixas foi adicionada ao backend, respeitando a visibilidade das listas.
- [x] Páginas de artista e faixa existem; a faixa pode ser favoritada, registrada no diário e avaliada. Resenhas de faixa podem ser criadas/editadas/excluídas, curtidas e comentadas; também aparecem na aba de resenhas do perfil.
- [x] Recomendações personalizadas usam até quatro gêneros mais escutados, excluem álbuns já ouvidos/avaliados/favoritados e explicam se a sugestão veio de um gênero do histórico ou da popularidade geral. O modelo é heurístico, sem treinamento nem personalização colaborativa.
- [~] Estatísticas implementam totais de escutas, álbuns/artistas distintos, média de avaliações, série mensal, gêneros, rankings e melhores notas. Métricas como tempo total de reprodução, sequências de dias e faixas mais ouvidas dependem de confirmação de escopo.
- [x] Exportação CSV e imagem PNG da retrospectiva anual são geradas no navegador a partir das estatísticas carregadas. A imagem é baixada e, quando o navegador oferece compartilhamento de arquivos, pode ser compartilhada diretamente; não há geração nem armazenamento no servidor.
- [~] Upload de avatar aceita PNG, JPEG e WebP até 2 MB e guarda em `priv/static/uploads`; em produção ainda falta escolher/configurar armazenamento persistente (por exemplo, bucket de objetos) e rotina de limpeza.
- [x] Listas limitam cada usuário a 100 listas e cada lista a 100 itens; título e descrição têm limites de tamanho validados.
- [~] MusicBrainz usa limite de chamadas, repetição com backoff, paginação de até 100 resultados e exige `MUSICBRAINZ_CONTACT` ou `MUSICBRAINZ_USER_AGENT` em produção; falta definir o contato real e configurar essa variável no ambiente de deploy.

## Prioridade 3 — confiança e operação

- [ ] Aumentar testes de contexto e de endpoints para catálogo, listas, social, avaliações, diário e estatísticas; hoje a cobertura é pequena.
- [ ] Automatizar formatação/testes em CI; o ambiente e os dados de demonstração já têm instruções locais em `backend/SETUP_BACKEND.md`.
- [ ] Preparar produção: configuração de segredos/DB, release e migrações, HTTPS, backups/observabilidade e política de arquivos enviados.
- [ ] Definir fluxos de conta esperados para produção (confirmação de e-mail, recuperação de senha, denúncia/bloqueio e exclusão/privacidade dos dados), caso façam parte do escopo.

## Critério de conclusão

O site estará funcional de ponta a ponta quando as telas principais lerem e gravarem dados persistentes pela API, as ações refletirem o estado após recarregar, estados de erro/vazio estiverem tratados e os fluxos principais forem cobertos por verificações automatizadas. Itens de produção e funcionalidades opcionais devem ser marcados conforme o escopo final do produto.

## O que ainda falta para fechar os itens parciais/abertos

- **Runtime local:** iniciar PostgreSQL com as credenciais de `backend/config/dev.exs`, executar `mix setup`, abrir o site e conferir `/api/health` e os fluxos de login, busca, listas e estatísticas. A sandbox desta revisão bloqueia conexão local ao PostgreSQL e ao navegador do usuário.
- **Acessibilidade e validação:** revisar teclado/foco/leitor de tela em todos os formulários, menus, abas e diálogos; padronizar erros por campo também nas ações de perfil, listas, avaliações, resenhas e comentários.
- **Estatísticas:** confirmar se tempo de reprodução, sequências de dias e rankings de faixas fazem parte do escopo antes de implementar esses indicadores.
- **Armazenamento de avatar em produção:** escolher/configurar o provedor (por exemplo, bucket de objetos), persistência, domínio/CDN e rotina de remoção de arquivos antigos.
- **Deploy:** definir os valores reais de `DATABASE_URL`, `SECRET_KEY_BASE`, `PHX_HOST` e contato MusicBrainz; configurar HTTPS, release/migrações, backups e observabilidade no ambiente escolhido.
- **Conta e comunidade:** decidir se o produto precisa de confirmação de e-mail, recuperação de senha, denúncia/bloqueio e exclusão/exportação de dados.
- **Confiança de alterações:** expandir os testes de contexto/API para as funcionalidades recentes e adicionar CI para formatação, compilação e testes.

## Revisão deste checklist

- Revisado contra `backend/lib/jukeboxd_web/router.ex` e os módulos de controllers/contextos existentes.
- Revisado contra os scripts em `backend/priv/static/js/` após a integração desta etapa; as páginas não carregam mais `data.js` e as telas conectadas usam a API como fonte dos dados principais.
- A retrospectiva em PNG foi adicionada a `stats.html` e `stats.js`, sincronizados também em `html/` e `js/`; o código do navegador passou em `node --check` e as alterações em `git diff --check`.
- Avaliações e resenhas de faixa usam as colunas `track_id` já existentes, rotas específicas e persistência na tabela compartilhada de notas/resenhas. A compilação Phoenix com `--warnings-as-errors`, `node --check` dos scripts atualizados e `git diff --check` passaram; não foi feito fluxo no navegador nem escrita de dados de usuário.
- A lista de resenhas do perfil combina resenhas de álbuns e faixas em ordem cronológica; a interface aponta cada resenha para sua página correspondente.
- A busca agora pagina todos os tipos; a home ordena popularidade pelas escutas dos sete dias anteriores; recomendações incluem a razão exibida; listas aceitam no máximo 100 por pessoa e 100 itens por lista.
- `scripts/sync-static.ps1` foi criado e documentado como etapa de sincronização do código-fonte do frontend para `backend/priv/static`.
- O checklist separa endpoint existente de integração da interface, para não classificar uma funcionalidade como concluída só porque existe no backend.
- A revisão incluiu `mix compile --warnings-as-errors`, verificação sintática dos scripts JavaScript, `git diff --check` e formatação. A suíte de testes e o fluxo no navegador/banco não foram executados nesta etapa.

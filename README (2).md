# Jukeboxd — guia do backend

O backend está implementado em Elixir/Phoenix, usa PostgreSQL/Ecto e serve o frontend pela mesma origem. O estado detalhado da integração e das pendências está em [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md); os passos de instalação e execução estão em [`backend/SETUP_BACKEND.md`](backend/SETUP_BACKEND.md).

## Tecnologias e execução

- Senhas: `pbkdf2_elixir` (não requer `nmake` nem compilador C).
- Sessões: cookie Phoenix `HttpOnly`; o navegador não guarda bearer token.
- Frontend e API: ambos em `http://localhost:4000`, sem servidor estático separado nem CORS no fluxo local.
- Conta de demonstração após seeds: `marina.a@jukeboxd.dev` / `senha123`.

```powershell
cd backend
mix deps.get
mix ecto.create
mix ecto.migrate
mix run priv/repo/seeds.exs
mix phx.server
```

Abra `http://localhost:4000/index.html`. Para revisar se banco e API respondem, use `http://localhost:4000/api/health`.

## API disponível

Rotas públicas incluem saúde/CSRF, cadastro/login, gêneros, busca de álbuns/artistas/faixas/usuários/listas, catálogo e detalhe de álbum/artista, resenhas e comentários, perfis, diário/favoritos públicos, listas visíveis e sugestões.

Com sessão incluem usuário atual/logout/edição de perfil, feed e estatísticas, seguir usuários, criar/editar/excluir listas e gerir seus itens, avaliar álbuns, escrever/editar/excluir resenhas, curtir/comentar, favoritar e registrar escutas.

As rotas exatas e seus verbos estão em [`backend/lib/jukeboxd_web/router.ex`](backend/lib/jukeboxd_web/router.ex). Os erros de validação usam `422` com `{ "errors": { "campo": ["mensagem"] } }`.

## Situação do frontend

Home, busca, álbum, artista, perfil, listas e estatísticas agora consultam a API para seus dados principais. A lista de pendências ainda inclui recomendações personalizadas, exportação, upload de avatar, página/ações de faixa, meia estrela, paginação, testes mais amplos e preparo para produção. Consulte [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) antes de considerar o produto concluído.

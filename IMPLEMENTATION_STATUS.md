# Estado do projeto

## O que já funciona

- Cadastro, login, logout e edição de perfil com foto de avatar salva no PostgreSQL. As senhas usam PBKDF2 e a sessão fica em cookie `HttpOnly` com proteção CSRF.
- Catálogo de artistas, álbuns e faixas com busca paginada e importação automática do MusicBrainz (com cache de 24h para evitar chamadas repetidas).
- Notas de meia estrela (0,5 a 5) para álbuns e faixas, resenhas com edição, exclusão, curtidas e comentários, favoritos e diário de escutas.
- Perfil público e próprio com vitrine de avaliações (com ordenação e filtros por gênero e nota), destaque configurável no disco, seguidores, seguindo e feed de atividades.
- Listas públicas e privadas com reordenação de itens, curtidas e seguidores.
- Estatísticas anuais do usuário com exportação em CSV e imagem PNG gerada no navegador.
- CI no GitHub Actions e deploy automático no Render.

## Próximos passos (F3)

- Testes end-to-end com Playwright cobrindo os fluxos principais da aplicação.
- Mais testes unitários em ExUnit para os contextos de catálogo, biblioteca, listas e avaliações.

## Fora do escopo por enquanto

- Recuperação de senha e confirmação por e-mail.
- Denúncia de conteúdo, bloqueio de usuários e exportação completa de dados (LGPD).
- Fotos de artistas via API externa (o MusicBrainz não fornece imagens de artistas).

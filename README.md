# Jukeboxd

Aplicação social para descoberta e avaliação de música, com frontend HTML/CSS/JavaScript e backend Elixir/Phoenix, PostgreSQL e Ecto.

## Executar localmente

Consulte [`backend/SETUP_BACKEND.md`](backend/SETUP_BACKEND.md) para preparar PostgreSQL, instalar dependências, executar migrações e iniciar o servidor. O Phoenix serve a interface e a API na mesma origem. Depois de iniciar, abra `http://localhost:4000/index.html`.

## Estado e próximos passos

O backend já implementa autenticação por sessão, catálogo e várias operações sociais. A integração das páginas ainda está incompleta: telas como início, busca, álbum, perfil, listas e estatísticas mantêm dependências de dados fictícios. O checklist atualizado, revisado contra as rotas e os scripts atuais, está em [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md).

## Estrutura

- `backend/` — aplicação Phoenix, API, banco, migrações, seeds e arquivos estáticos servidos localmente.
- `html/`, `css/`, `js/` — cópias do frontend original. A interface servida pelo Phoenix está em `backend/priv/static/`; mantenha isso em mente ao editar até a duplicação ser removida/automatizada.

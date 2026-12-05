# Jukeboxd

Aplicação social para descoberta e avaliação de música, com frontend HTML/CSS/JavaScript e backend Elixir/Phoenix, PostgreSQL e Ecto.

## Executar localmente

Consulte [`backend/SETUP_BACKEND.md`](backend/SETUP_BACKEND.md) para preparar PostgreSQL, instalar dependências, executar migrações e iniciar o servidor. O Phoenix serve a interface e a API na mesma origem. Depois de iniciar, abra `http://localhost:4000/index.html`.

## Estado e próximos passos

As telas principais (início, busca, álbum, faixa, artista, perfil, listas, estatísticas, login e cadastro) leem e gravam pela API Phoenix; não há mais dados fictícios nas páginas. O checklist atualizado, revisado contra as rotas e os scripts atuais, está em [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md).

## Estrutura

- `backend/` — aplicação Phoenix, API, banco, migrações, seeds e arquivos estáticos servidos localmente.
- `html/`, `css/`, `js/` — **fonte editável** do frontend. As páginas usam caminhos relativos à raiz (`css/main.css`, `js/api.js`), sem `../`.
- `backend/priv/static/` — cópia servida pelo Phoenix. **Não edite à mão:** depois de alterar `html/`, `css/` ou `js/`, rode no PowerShell, a partir da raiz do projeto:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1          # sincroniza
powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1 -Check   # só verifica (código de saída 1 se houver diferença)
```

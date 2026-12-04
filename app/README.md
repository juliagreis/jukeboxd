# Jukeboxd

Jukeboxd é um site para avaliar discos, no estilo de um diário de música. A pessoa cria uma conta, procura álbuns, dá nota, escreve resenhas, registra o que escutou e monta listas.

O projeto é feito em Elixir com Phoenix, e os dados ficam em um banco PostgreSQL. As páginas são geradas no servidor (HTML), sem LiveView e sem JavaScript pesado.

## O que funciona

- Cadastro, login e logout, com senha guardada com bcrypt.
- Início com os álbuns mais bem avaliados, os com mais avaliações, os mais novos e as resenhas recentes.
- Busca por álbuns, músicas, artistas, usuários e listas.
- Página do álbum com faixas, notas, resenhas e álbuns parecidos.
- Nota de 0,5 a 5 estrelas, de meio em meio.
- Resenha (cada pessoa escreve uma por álbum). Apagar a resenha mantém a nota. Remover a nota de um álbum que tem resenha é recusado: apague a resenha antes.
- Favoritos e diário de escuta (com data e anotação).
- Perfil público e edição do próprio perfil.
- Listas de álbuns: criar, editar, apagar, adicionar e remover álbuns. As listas de todo mundo podem ser vistas por qualquer visitante.
- Estatísticas por ano, com base no seu diário e nas suas notas.
- Seguir e deixar de seguir pessoas, com contadores e listas de seguidores e de quem se segue no perfil.
- Feed com as resenhas e escutas de quem você segue, e, no início, a atividade recente e sugestões de quem seguir.

## Requisitos

- Elixir 1.17 ou mais novo (o projeto foi testado com Elixir 1.18 e Erlang/OTP 27).
- Erlang/OTP.
- PostgreSQL rodando em `127.0.0.1:5432`.
- Internet na primeira instalação (baixa as dependências). As capas e as fontes também vêm da internet (picsum.photos e Google Fonts); sem conexão o site funciona, mas sem as imagens.

## Instalação no Mac

1. Instale as ferramentas com o Homebrew:

   ```bash
   brew install elixir postgresql@16
   brew services start postgresql@16
   ```

2. O Postgres do Homebrew não cria o usuário `postgres`. Crie-o com a senha `postgres`:

   ```bash
   createuser -s postgres
   psql -d postgres -c "ALTER USER postgres PASSWORD 'postgres'"
   ```

   Se o comando não for encontrado, adicione a pasta `bin` do Postgres ao PATH (o `brew info postgresql@16` mostra qual).

3. Instale o gerenciador de pacotes do Elixir:

   ```bash
   mix local.hex --force
   mix local.rebar --force
   ```

## Instalação no Windows

O Windows ainda não foi testado neste projeto. Os passos abaixo são o caminho esperado.

1. Instale o Elixir pelo instalador oficial (https://elixir-lang.org/install.html). Ele também instala o Erlang/OTP.
2. Instale o PostgreSQL pelo instalador oficial (https://www.postgresql.org/download/windows/). Quando ele pedir a senha do usuário `postgres`, use `postgres` e mantenha a porta `5432`.
3. Instale as ferramentas de C++ do Visual Studio (Visual Studio Build Tools, carga de trabalho "Desenvolvimento para desktop com C++"). Elas são necessárias para compilar o `bcrypt_elixir`, que guarda as senhas.
4. Abra um novo PowerShell (para ele enxergar os programas recém-instalados) e rode:

   ```powershell
   mix local.hex --force
   mix local.rebar --force
   ```

Nos comandos abaixo, use o PowerShell na pasta do projeto.

## Configuração do banco

Em desenvolvimento e nos testes o projeto se conecta assim (arquivos `config/dev.exs` e `config/test.exs`):

- usuário: `postgres`
- senha: `postgres`
- servidor: `127.0.0.1`, porta `5432`
- banco de desenvolvimento: `jukeboxd_dev`
- banco dos testes: `jukeboxd_test`

Se o seu Postgres usa outra senha, troque nesses dois arquivos. Os bancos são criados pelos comandos abaixo; você não precisa criá-los à mão.

> As chaves de `config/dev.exs` e `config/test.exs` e a senha `senha123` dos usuários de exemplo servem só para uso local. As seeds (`priv/repo/seeds.exs`) criam usuários com essa senha e não devem rodar em produção.

## Rodando o projeto

Na pasta do projeto (`app`):

```bash
mix setup
mix phx.server
```

O `mix setup` baixa as dependências, cria o banco, cria as tabelas, carrega os dados de exemplo e monta o CSS e o JavaScript. Depois, abra http://localhost:4000.

Login de teste: `marina.a@jukeboxd.dev` com a senha `senha123`. As seeds criam mais quatro usuários (`theo.f`, `bia.n`, `cae.r` e `sol.a`, todos com `@jukeboxd.dev` e a mesma senha).

## Atualizando o projeto

Depois de baixar uma versão nova, rode `mix ecto.migrate` para criar as tabelas que faltam (a de seguidores, por exemplo). As seeds só rodam em banco vazio: quem já tem o banco com os dados de exemplo não recebe os seguidores de exemplo. Para tê-los, rode `mix ecto.reset`, que apaga os dados locais e recria tudo.

## Testes

```bash
mix test
```

Precisa do Postgres ligado. Os testes usam o banco `jukeboxd_test`, que é criado sozinho, e não mexem nos dados de desenvolvimento.

## Zerar o banco

```bash
mix ecto.reset
```

Apaga o banco de desenvolvimento, recria as tabelas e carrega os dados de exemplo de novo. Tudo o que você cadastrou some.

## Estrutura das pastas

```
app/
  assets/             CSS (css/) e JavaScript (js/app.js, só o menu e os avisos)
  config/             configuração de dev, test e produção
  lib/jukeboxd/       regras do sistema, separadas por assunto
    accounts.ex         usuários, cadastro e login
    catalog.ex          artistas, álbuns, faixas e buscas
    reviews.ex          notas e resenhas
    social.ex           seguidores, sugestões e feed
    library.ex          favoritos e diário
    lists.ex            listas de álbuns
    stats.ex            estatísticas do ano
  lib/jukeboxd_web/   a parte web
    router.ex           as rotas
    user_auth.ex        login e proteção das rotas
    controllers/        um controller por assunto, com as páginas (.heex) ao lado
    components/         cabeçalho, rodapé e peças reutilizáveis
  priv/repo/          migrations (tabelas) e seeds (dados de exemplo)
  test/               testes das regras e das páginas
```

Os controllers só leem os parâmetros, chamam as regras em `lib/jukeboxd` e mostram a página. Quem fala com o banco são as regras.

## Problemas comuns

- **`connection refused` ou erro de conexão com o banco:** o Postgres não está ligado ou a senha não é `postgres`. Ligue o serviço e confira `config/dev.exs`.
- **`role "postgres" does not exist` (Mac):** faltou criar o usuário; veja o passo 2 da instalação no Mac.
- **Erro ao compilar `bcrypt_elixir` (Windows):** faltam as ferramentas de C++ do Visual Studio. Instale-as, abra um novo PowerShell e rode `mix deps.compile bcrypt_elixir --force`.
- **Porta 4000 em uso:** use outra porta. No Mac: `PORT=4001 mix phx.server`. No PowerShell: `$env:PORT=4001; mix phx.server`.
- **Site sem estilo:** rode `mix assets.build`.
- **Sem imagens de capa:** as capas vêm da internet (picsum.photos); confira a conexão.

## O que ficou para depois

Ainda não existem:

- recomendações personalizadas;
- catálogo vindo do MusicBrainz (hoje o catálogo vem das seeds);
- nota em músicas (a nota é só por álbum);
- seguir listas de outras pessoas;
- exportação das estatísticas ou do retrospecto do ano.

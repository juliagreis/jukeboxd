# Dados de demonstração: álbuns reais (ids do MusicBrainz, capas do Cover Art Archive) lidos de
# priv/repo/catalog_seed.json, que foi montado com a API do MusicBrainz e só traz capas que existem.
#
#   mix run priv/repo/seeds.exs      (ou `mix ecto.setup`, que já roda as seeds)
#   mix ecto.reset                   (apaga tudo e recria)
#
# Usuários de teste (senha de todos: senha123):
#   marina.a@jukeboxd.dev  theo.f@jukeboxd.dev  bia.n@jukeboxd.dev
#   cae.r@jukeboxd.dev     sol.a@jukeboxd.dev

alias Jukeboxd.{Accounts, Library, Repo, Reviews}
alias Jukeboxd.Accounts.User
alias Jukeboxd.Catalog.{Album, AlbumGenre, Artist, Genre, Track}
alias Jukeboxd.Lists.{List, ListItem}
alias Jukeboxd.Social
alias Jukeboxd.Social.Follow

# Cria as contas demo que faltam e atualiza somente as senhas dessas contas
# conhecidas para PBKDF2. Isso também funciona quando o catálogo já existe.
users =
  for {key, name, handle} <- [
        {:marina, "Marina Alves", "marina.a"},
        {:theo, "Théo Fontenele", "theo.f"},
        {:bia, "Bia Nunes", "bia.n"},
        {:cae, "Caê Ribeiro", "cae.r"},
        {:sol, "Sol Amaral", "sol.a"}
      ],
      into: %{} do
    email = "#{handle}@jukeboxd.dev"

    user =
      case Repo.get_by(User, email: email) do
        nil ->
          {:ok, user} =
            Accounts.register_user(%{
              "name" => name,
              "handle" => handle,
              "email" => email,
              "password" => "senha123"
            })

          user

        user ->
          {:ok, user} = Accounts.update_password(user, "senha123")
          user
      end

    {key, user}
  end

if Repo.aggregate(Artist, :count) > 0 do
  IO.puts("Seeds já aplicadas, nada a fazer. Use `mix ecto.reset` para recriar o banco.")
else
  ## Artistas e álbuns -----------------------------------------------------
  catalog =
    __DIR__
    |> Path.join("catalog_seed.json")
    |> File.read!()
    |> Jason.decode!()

  title_fix = %{
    "Un verano sin ti" => "Un Verano Sin Ti",
    "Escândalo íntimo" => "Escândalo Íntimo"
  }

  strip_live = &String.replace(&1, ~r/\s*(\(Ao Vivo\)|- Ao Vivo)/, "")

  artists =
    catalog
    |> Enum.uniq_by(& &1["artist_mbid"])
    |> Map.new(fn row ->
      {row["artist_mbid"], Repo.insert!(%Artist{mbid: row["artist_mbid"], name: row["artist"]})}
    end)

  albums =
    Map.new(catalog, fn row ->
      tracks_count = length(row["tracks"])

      {String.to_atom(row["key"]),
       Repo.insert!(%Album{
         mbid: row["mbid"],
         title: Map.get(title_fix, row["title"], row["title"]),
         artist_id: artists[row["artist_mbid"]].id,
         release_year: row["year"],
         primary_type: "Album",
         genre: row["genre"],
         tracks_count: tracks_count,
         # as faixas já vêm do catalog_seed.json; sem isto a 1ª visita ao álbum consulta o MusicBrainz
         synced_at: DateTime.utc_now(:second),
         cover_url: "https://coverartarchive.org/release-group/#{row["mbid"]}/front-500"
       })}
    end)

  genres =
    catalog
    |> Enum.map(& &1["genre"])
    |> Enum.uniq()
    |> Map.new(fn name -> {name, Repo.insert!(%Genre{name: name})} end)

  for row <- catalog do
    Repo.insert!(%AlbumGenre{
      album_id: albums[String.to_atom(row["key"])].id,
      genre_id: genres[row["genre"]].id
    })
  end

  ## Faixas -----------------------------------------------------------------
  for row <- catalog, {[title, seconds], position} <- Enum.with_index(row["tracks"], 1) do
    Repo.insert!(%Track{
      album_id: albums[String.to_atom(row["key"])].id,
      position: position,
      title: strip_live.(title),
      length_seconds: seconds
    })
  end

  ## Usuários ---------------------------------------------------------------
  {:ok, _} =
    Accounts.update_profile(users.marina, %{
      "bio" =>
        "Colecionadora de vinis antigos e caçadora de b-sides esquecidos. Sempre em busca do próximo álbum favorito."
    })

  ## Notas ------------------------------------------------------------------
  ratings = [
    {:theo, :showgirl, 3.5},
    {:bia, :showgirl, 4},
    {:cae, :showgirl, 3},
    {:marina, :showgirl, 3.5},
    {:sol, :debi, 5},
    {:marina, :debi, 4.5},
    {:theo, :debi, 4.5},
    {:bia, :debi, 4},
    {:marina, :portas, 5},
    {:theo, :portas, 4.5},
    {:cae, :portas, 4.5},
    {:marina, :caju, 4.5},
    {:sol, :caju, 4},
    {:bia, :caju, 5},
    {:marina, :divide, 4},
    {:cae, :divide, 4.5},
    {:marina, :oliviar, 4},
    {:sol, :oliviar, 3.5},
    {:bia, :molho, 3.5},
    {:cae, :molho, 4},
    {:theo, :manifesto, 4},
    {:sol, :verano, 4.5},
    {:bia, :arirang, 4},
    {:marina, :amarelo, 5},
    {:cae, :violeta, 4},
    {:theo, :sombr, 4}
  ]

  for {user_key, album_key, value} <- ratings do
    {:ok, _} = Reviews.rate_album(users[user_key], albums[album_key].id, value)
  end

  ## Resenhas ---------------------------------------------------------------
  reviews = [
    {:sol, :debi,
     "Começa com a plena de NUEVAYoL e não larga mais. Dá pra sentir que o Bad Bunny estava com saudade de casa, e isso vira o disco mais caloroso dele."},
    {:theo, :portas,
     "Disco de quem não tem pressa. A Marisa deixa o violão e a voz respirarem, e Calma funciona como um abraço de três minutos."},
    {:bia, :caju,
     "O Liniker canta como se estivesse no seu ouvido. A faixa-título é bonita demais, e Tudo me pegou de surpresa no ônibus."},
    {:cae, :divide,
     "Noah Kahan escreve sobre cidade pequena melhor que quase todo mundo. End of August abre devagar e vai apertando o peito."},
    {:bia, :showgirl,
     "Gostei mais do que esperava. The Fate of Ophelia gruda, mas lá pela metade o disco repete a fórmula e eu fiquei esperando um refrão maior."},
    {:marina, :amarelo,
     "Principia já diz o que vem pela frente: sampler, teatro e muita ideia. Um disco que ensina e ainda faz dançar."},
    {:cae, :molho,
     "Pagode bom pra ouvir de carro cheio. Saudade Inconveniente é sofrência na dose certa, sem exagero."},
    {:marina, :oliviar,
     "A Olivia segue sendo a melhor em transformar desastre amoroso em refrão. drop dead abre bem e stupid song é a que eu mais repeti."}
  ]

  for {user_key, album_key, body} <- reviews do
    {:ok, _} = Reviews.create_review(users[user_key], albums[album_key].id, %{"body" => body})
  end

  ## Favoritos e diário da Marina ---------------------------------------------
  for key <- [:portas, :caju, :amarelo, :verano] do
    {:ok, _} = Library.add_favorite(users.marina, albums[key].id)
  end

  today = Date.utc_today()

  for {days_ago, key} <- [
        {2, :divide},
        {5, :caju},
        {9, :debi},
        {14, :equilibrivm},
        {21, :oliviar},
        {27, :showgirl}
      ] do
    {:ok, _} =
      Library.log_entry(users.marina, albums[key].id, %{
        "listened_on" => Date.to_iso8601(Date.add(today, -days_ago))
      })
  end

  ## Relações sociais, listas e feed ---------------------------------------
  for {follower, followee} <- [{:marina, :theo}, {:marina, :bia}, {:theo, :marina}] do
    Repo.insert!(%Follow{follower_id: users[follower].id, followee_id: users[followee].id})
  end

  list_rows = [
    {:chuva, :cae, "Pra dias de chuva", "Folk, MPB e soul para janela embaçada e café coado.",
     [:divide, :portas, :caju, :artloving], 132, "/images/lists/cha-chuva.jpg"},
    {:estreias, :marina, "O pop que mandou em 2026",
     "Os discos de pop que mais tocaram aqui em casa este ano.",
     [:oliviar, :showgirl, :sombr, :arirang, :artloving], 268, "/images/lists/palco.jpg"},
    {:synth, :bia, "Pra dançar na cozinha",
     "Reggaeton, corrido tumbado e pop brasileiro para ninguém ficar parado.",
     [:debi, :verano, :dinastia, :equilibrivm], 401, "/images/lists/luzes.jpg"},
    {:estrada, :sol, "Pra ouvir no churrasco", "Sertanejo e pagode ao vivo, sem tempo ruim.",
     [:manifesto, :molho, :vocesdeus], 87, "/images/lists/estrada.jpg"},
    {:cordas, :theo, "Brasil além do sertanejo",
     "MPB, rap, pop e rock nacional que não podem faltar na estante.",
     [:portas, :amarelo, :caju, :violeta, :escandalo], 54, "/images/lists/cordas.jpg"},
    {:silencio, :marina, "Para ouvir em silêncio",
     "Álbuns que pedem atenção total, sem celular por perto.", [:divide, :portas, :violeta], 19,
     nil}
  ]

  lists =
    Map.new(list_rows, fn {key, user_key, title, description, album_keys, likes, cover} ->
      list =
        Repo.insert!(%List{
          user_id: users[user_key].id,
          title: title,
          description: description,
          cover_url: cover,
          likes_count: likes,
          items_count: length(album_keys)
        })

      album_keys
      |> Enum.with_index(1)
      |> Enum.each(fn {album_key, position} ->
        Repo.insert!(%ListItem{
          list_id: list.id,
          album_id: albums[album_key].id,
          position: position
        })
      end)

      {key, list}
    end)

  for key <- [:synth, :chuva] do
    Repo.insert!(%Jukeboxd.Lists.ListFollow{list_id: lists[key].id, user_id: users.marina.id})
  end

  # notas e resenhas já geram atividades reais (com metadata); faltam favorito e lista
  {:ok, _} = Library.add_favorite(users.sol, albums.portas.id)

  {:ok, _} =
    Social.record(users.cae, :created_list, :list, lists.chuva.id, %{title: lists.chuva.title})

  ## Datas espalhadas pelos últimos ~10 dias, determinísticas (por ordem de criação) ----
  for {table, cols} <- [
        {"ratings", ["inserted_at", "updated_at"]},
        {"reviews", ["inserted_at", "updated_at"]},
        {"activities", ["inserted_at"]},
        {"follows", ["inserted_at"]},
        {"diary_entries", ["inserted_at", "updated_at"]},
        {"notifications", ["inserted_at"]}
      ] do
    sets = Enum.map_join(cols, ", ", &"#{&1} = s.ts")

    Repo.query!("""
    UPDATE #{table} t SET #{sets}
    FROM (
      SELECT ctid AS row_id,
             date_trunc('second', (now() AT TIME ZONE 'utc') - ((row_number() OVER (ORDER BY inserted_at) * 7919) % 14400) * interval '1 minute') AS ts
      FROM #{table}
    ) s
    WHERE t.ctid = s.row_id
    """)
  end

  IO.puts("""

  Seeds aplicadas:
    #{map_size(artists)} artistas, #{map_size(albums)} álbuns, #{map_size(users)} usuários.
    Login de teste: marina.a@jukeboxd.dev / senha123
  """)
end

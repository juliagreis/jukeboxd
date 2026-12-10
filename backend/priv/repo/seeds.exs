# Dados de demonstração: os mesmos artistas/álbuns do front-end (js/data.js).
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
  ## Artistas ---------------------------------------------------------------
  artists =
    [
      nebula: "Nebula Coast",
      rio: "Rio Marrom",
      vitrola: "Vitrola Elétrica",
      sombra: "Sombra Neon",
      mares: "Marés Baixas",
      cobre: "Cobre & Cia"
    ]
    |> Map.new(fn {key, name} ->
      {key,
       Repo.insert!(%Artist{
         name: name,
         image_url: "https://picsum.photos/seed/artist-#{key}/300/300"
       })}
    end)

  ## Álbuns -----------------------------------------------------------------
  album_rows = [
    {:fita, "Fita Cassete", :nebula, 2024, "Indie Rock"},
    {:sinais, "Sinais de Rádio", :rio, 2023, "MPB Experimental"},
    {:vidro, "Disco de Vidro", :vitrola, 2022, "Synth-pop"},
    {:neon, "Luz de Néon", :sombra, 2024, "Dream Pop"},
    {:mare, "Maré Vazia", :mares, 2021, "Folk"},
    {:latao, "Latão", :cobre, 2023, "Jazz Fusion"},
    {:poeira, "Poeira Estelar", :nebula, 2021, "Indie Rock"},
    {:agua, "Água Parada", :mares, 2023, "Folk"},
    {:circuito, "Circuito Aberto", :sombra, 2022, "Synth-pop"},
    {:terra, "Terra Firme", :rio, 2024, "MPB Experimental"},
    {:metro, "Metrônomo", :vitrola, 2020, "Synth-pop"},
    {:bronze, "Bronze Fosco", :cobre, 2021, "Jazz Fusion"}
  ]

  albums =
    Map.new(album_rows, fn {key, title, artist_key, year, genre} ->
      {key,
       Repo.insert!(%Album{
         title: title,
         artist_id: artists[artist_key].id,
         release_year: year,
         genre: genre,
         cover_url: "https://picsum.photos/seed/album-#{key}/500/500"
       })}
    end)

  genres =
    album_rows
    |> Enum.map(&elem(&1, 4))
    |> Enum.uniq()
    |> Map.new(fn name -> {name, Repo.insert!(%Genre{name: name})} end)

  for {_key, _title, _artist, _year, genre} = row <- album_rows do
    album = albums[elem(row, 0)]
    Repo.insert!(%AlbumGenre{album_id: album.id, genre_id: genres[genre].id})
  end

  ## Faixas -----------------------------------------------------------------
  fita_tracks = [
    {"Abertura", 192},
    {"Fita Cassete", 241},
    {"Rebobinar", 168},
    {"Lado B", 235},
    {"Estática", 200},
    {"Encerramento", 284}
  ]

  for {key, album} <- albums do
    tracks =
      if key == :fita,
        do: fita_tracks,
        else: for(n <- 1..8, do: {"Faixa #{n}", 150 + n * 17})

    tracks
    |> Enum.with_index(1)
    |> Enum.each(fn {{title, seconds}, position} ->
      Repo.insert!(%Track{
        album_id: album.id,
        position: position,
        title: title,
        length_seconds: seconds
      })
    end)
  end

  ## Usuários ---------------------------------------------------------------
  {:ok, _} =
    Accounts.update_profile(users.marina, %{
      "bio" =>
        "Colecionadora de vinis antigos e caçadora de b-sides esquecidos. Sempre em busca do próximo álbum favorito."
    })

  ## Notas ------------------------------------------------------------------
  ratings = [
    {:theo, :fita, 5}, {:bia, :fita, 4}, {:cae, :fita, 4.5}, {:marina, :fita, 4.5},
    {:sol, :vidro, 5}, {:marina, :vidro, 5}, {:theo, :vidro, 4.5}, {:bia, :vidro, 4.5},
    {:marina, :latao, 4}, {:theo, :latao, 4.5}, {:cae, :latao, 4},
    {:marina, :terra, 4.5}, {:sol, :terra, 4}, {:bia, :terra, 4.5},
    {:marina, :circuito, 3.5}, {:cae, :circuito, 4},
    {:marina, :neon, 4}, {:sol, :neon, 3.5},
    {:bia, :mare, 3.5}, {:cae, :mare, 4}
  ]

  for {user_key, album_key, value} <- ratings do
    {:ok, _} = Reviews.rate_album(users[user_key], albums[album_key].id, value)
  end

  ## Resenhas ---------------------------------------------------------------
  reviews = [
    {:theo, :fita,
     "Um dos discos mais coesos do ano. A faixa-título sozinha já vale o disco inteiro. A produção lembra fitas gravadas em casa, no melhor sentido possível."},
    {:bia, :fita,
     "Muito bom do início ao fim, ainda que a segunda metade perca um pouco de fôlego perto da terceira faixa."},
    {:cae, :fita,
     "Nebula Coast continua evoluindo sem perder a identidade. As camadas vocais em “Estática” são hipnotizantes."},
    {:sol, :vidro,
     "Referência absoluta de synth-pop nos últimos anos. Escuto inteiro sem pular nenhuma faixa."}
  ]

  for {user_key, album_key, body} <- reviews do
    {:ok, _} = Reviews.create_review(users[user_key], albums[album_key].id, %{"body" => body})
  end

  ## Favoritos e diário da Marina ---------------------------------------------
  for key <- [:vidro, :fita, :latao, :terra] do
    {:ok, _} = Library.add_favorite(users.marina, albums[key].id)
  end

  today = Date.utc_today()

  for {days_ago, key} <- [{2, :terra}, {5, :vidro}, {9, :latao}, {14, :fita}, {21, :circuito}, {27, :neon}] do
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
    {:chuva, :cae, "Discos para ouvir chovendo", "Uma seleção para dias cinzentos, café coado e janela embaçada.", [:mare, :agua, :sinais, :metro], 132, "/images/lists/cha-chuva.jpg"},
    {:estreias, :marina, "Melhores estreias de 2024", "Álbuns de estreia que mais me surpreenderam este ano.", [:fita, :neon, :circuito, :terra, :poeira], 268, "/images/lists/palco.jpg"},
    {:synth, :bia, "Synth-pop essencial", "Do synth clássico ao contemporâneo, para quem está chegando no gênero.", [:vidro, :circuito, :metro, :neon], 401, "/images/lists/luzes.jpg"},
    {:estrada, :sol, "Trilha para estrada", "Discos que combinam com janela aberta e pouca pressa.", [:terra, :sinais, :mare], 87, "/images/lists/estrada.jpg"},
    {:cordas, :theo, "Cordas e madeira", "Violões, baixos e bateria sem pressa.", [:latao, :bronze, :agua], 54, "/images/lists/cordas.jpg"},
    {:silencio, :marina, "Para ouvir em silêncio", "Álbuns que pedem atenção total, sem celular por perto.", [:poeira, :mare, :neon], 19, nil}
  ]

  lists =
    Map.new(list_rows, fn {key, user_key, title, description, album_keys, likes, cover} ->
      list = Repo.insert!(%List{user_id: users[user_key].id, title: title, description: description, cover_url: cover, likes_count: likes, items_count: length(album_keys)})
      album_keys |> Enum.with_index(1) |> Enum.each(fn {album_key, position} -> Repo.insert!(%ListItem{list_id: list.id, album_id: albums[album_key].id, position: position}) end)
      {key, list}
    end)

  # notas e resenhas já geram atividades reais (com metadata); faltam favorito e lista
  {:ok, _} = Library.add_favorite(users.sol, albums.latao.id)
  {:ok, _} = Social.record(users.cae, :created_list, :list, lists.chuva.id, %{title: lists.chuva.title})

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

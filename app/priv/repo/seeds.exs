# Dados de demonstração — os mesmos artistas/álbuns do front-end (js/data.js).
# Tudo em uma transação: se algo falhar, nada fica gravado.
#
#   mix run priv/repo/seeds.exs      (ou `mix ecto.setup`, que já roda as seeds)
#   mix ecto.reset                   (apaga tudo e recria)
#
# Usuários de teste (senha de todos: senha123):
#   marina.a@jukeboxd.dev  theo.f@jukeboxd.dev  bia.n@jukeboxd.dev
#   cae.r@jukeboxd.dev     sol.a@jukeboxd.dev

alias Jukeboxd.{Accounts, Library, Lists, Repo, Reviews, Social}
alias Jukeboxd.Catalog.{Album, Artist, Track}

if Repo.aggregate(Artist, :count) > 0 do
  IO.puts("Seeds já aplicadas — nada a fazer. Use `mix ecto.reset` para recriar o banco.")
else
  Repo.transaction(fn ->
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
    users =
      for {key, name, handle} <- [
            {:marina, "Marina Alves", "marina.a"},
            {:theo, "Théo Fontenele", "theo.f"},
            {:bia, "Bia Nunes", "bia.n"},
            {:cae, "Caê Ribeiro", "cae.r"},
            {:sol, "Sol Amaral", "sol.a"}
          ],
          into: %{} do
        {:ok, user} =
          Accounts.register_user(%{
            "name" => name,
            "handle" => handle,
            "email" => "#{handle}@jukeboxd.dev",
            "password" => "senha123"
          })

        {key, user}
      end

    {:ok, _} =
      Accounts.update_profile(users.marina, %{
        "bio" =>
          "Colecionadora de vinis antigos e caçadora de b-sides esquecidos. Sempre em busca do próximo álbum favorito."
      })

    ## Notas ------------------------------------------------------------------
    ratings = [
      {:theo, :fita, 5},
      {:bia, :fita, 4},
      {:cae, :fita, 4.5},
      {:marina, :fita, 4.5},
      {:sol, :vidro, 5},
      {:marina, :vidro, 5},
      {:theo, :vidro, 4.5},
      {:bia, :vidro, 4.5},
      {:marina, :latao, 4},
      {:theo, :latao, 4.5},
      {:cae, :latao, 4},
      {:marina, :terra, 4.5},
      {:sol, :terra, 4},
      {:bia, :terra, 4.5},
      {:marina, :circuito, 3.5},
      {:cae, :circuito, 4},
      {:marina, :neon, 4},
      {:sol, :neon, 3.5},
      {:bia, :mare, 3.5},
      {:cae, :mare, 4}
    ]

    for {user_key, album_key, value} <- ratings do
      {:ok, _} = Reviews.rate_album(users[user_key], albums[album_key].id, value)
    end

    ## Resenhas ---------------------------------------------------------------
    reviews = [
      {:theo, :fita,
       "Um dos discos mais coesos do ano. A faixa-título sozinha já vale o disco inteiro — a produção lembra fitas gravadas em casa, no melhor sentido possível."},
      {:bia, :fita,
       "Muito bom do início ao fim, ainda que a segunda metade perca um pouco de fôlego perto da terceira faixa."},
      {:cae, :fita,
       "Nebula Coast continua evoluindo sem perder a identidade. As camadas vocais em “Estática” são hipnotizantes."},
      {:sol, :vidro,
       "Referência absoluta de synth-pop nos últimos anos. Escuto inteiro sem pular nenhuma faixa."}
    ]

    for {user_key, album_key, body} <- reviews do
      # a nota da resenha é a mesma da tabela acima
      {_, _, value} = Enum.find(ratings, &match?({^user_key, ^album_key, _}, &1))

      {:ok, _} =
        Reviews.create_review(users[user_key], albums[album_key].id, %{
          "body" => body,
          "rating" => value
        })
    end

    ## Favoritos e diário da Marina ---------------------------------------------
    for key <- [:vidro, :fita, :latao, :terra] do
      {:ok, _} = Library.add_favorite(users.marina, albums[key].id)
    end

    today = NaiveDateTime.to_date(NaiveDateTime.local_now())

    for {days_ago, key} <- [
          {2, :terra},
          {5, :vidro},
          {9, :latao},
          {14, :fita},
          {21, :circuito},
          {27, :neon}
        ] do
      {:ok, _} =
        Library.log_entry(users.marina, albums[key].id, %{
          "listened_on" => Date.to_iso8601(Date.add(today, -days_ago))
        })
    end

    ## Listas -----------------------------------------------------------------
    lists = [
      {:cae, "Discos para ouvir chovendo",
       "Uma seleção para dias cinzentos, café coado e janela embaçada.",
       [:mare, :agua, :sinais, :metro]},
      {:marina, "Melhores estreias de 2024",
       "Álbuns de estreia que mais me surpreenderam este ano.",
       [:fita, :neon, :circuito, :terra, :poeira]},
      {:bia, "Synth-pop essencial",
       "Do synth clássico ao contemporâneo — uma introdução ao gênero.",
       [:vidro, :circuito, :metro, :neon]},
      {:marina, "Jazz para trabalhar", "Instrumentais e fusões leves para manter o foco.",
       [:latao, :bronze]},
      {:sol, "Favoritos da década",
       "Os discos que definiram os últimos dez anos, na minha visão.",
       [:fita, :vidro, :latao, :terra, :sinais, :poeira]},
      {:theo, "Para descobrir MPB nova", "Nomes atuais que estão reinventando a MPB.",
       [:sinais, :terra]}
    ]

    for {user_key, title, description, album_keys} <- lists do
      {:ok, list} =
        Lists.create_list(users[user_key], %{"title" => title, "description" => description})

      for key <- album_keys do
        {:ok, _} = Lists.add_album(users[user_key], list.id, albums[key].id)
      end
    end

    ## Seguidores e escutas de quem a Marina segue -------------------------------
    for {days_ago, user_key, key} <- [{1, :theo, :latao}, {3, :bia, :mare}, {4, :sol, :neon}] do
      {:ok, _} =
        Library.log_entry(users[user_key], albums[key].id, %{
          "listened_on" => Date.to_iso8601(Date.add(today, -days_ago))
        })
    end

    for {follower, followed} <- [
          {:marina, :theo},
          {:marina, :bia},
          {:marina, :sol},
          {:theo, :marina},
          {:bia, :marina},
          {:cae, :marina},
          {:cae, :theo},
          {:sol, :bia}
        ] do
      {:ok, _} = Social.follow(users[follower], users[followed].handle)
    end

    IO.puts("""

    Seeds aplicadas:
      #{map_size(artists)} artistas, #{map_size(albums)} álbuns, #{map_size(users)} usuários.
      Login de teste: marina.a@jukeboxd.dev / senha123
    """)
  end)
end

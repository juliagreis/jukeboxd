defmodule Jukeboxd.Repo.Migrations.TidyDemoLists do
  use Ecto.Migration

  # Só no banco do site no ar: dá títulos de uso real às listas das contas de exemplo e transforma
  # as três "Lista E2E" (vazias, criadas por testes) em listas com álbuns. Tudo por id; em outro
  # banco nenhuma linha bate e nada muda. Listas de pessoas reais não são tocadas.
  @renames [
    {"10418d2c-95fc-49d6-8888-665718c287ff", "pra domingo de chuva",
     "coloca um café e deixa tocar", "/images/lists/cha-chuva.jpg"},
    {"5443a3c7-cebf-4960-8e3d-75bddd3cb8e7", "synth pra dirigir à noite",
     "o que toca quando pego a estrada depois das dez", "/images/lists/estrada.jpg"},
    {"075e8d4f-fdc4-4e48-a406-ce393dc65c94", "estreias que não saíram do meu fone em 2024",
     "primeiros discos que me pegaram de surpresa", nil},
    {"9dd25dd0-be4b-48aa-8063-940a599aff08", "MPB que meu pai botava no carro",
     "viagem pra praia, vidro aberto e esses discos no repeat", nil},
    {"6eef3650-3fc1-4c89-98ce-64a08e2959c4", "2024 foi um ano bom", "não consegui deixar nenhum de fora", nil},
    {"a46007ac-39a6-407a-89d6-6091cadd2dde", "pra faxina de sábado",
     "volume alto e a casa fica limpa em uma hora", "/images/lists/luzes.jpg"}
  ]

  @items %{
    "9dd25dd0-be4b-48aa-8063-940a599aff08" => ~w(
      76554df0-0f5c-4e85-8490-fa0a80391bef 7ea6bcc3-11c1-412b-80e3-dd1ce9a76dee
      7101ccf6-0080-42de-861d-4aac92dac292 c9ea62f4-0852-435e-8da9-6b4259db1418
      3e88d718-01d6-4f17-b877-ea7d9a99d893 b9914393-a435-4eb2-b683-1b3c2f2eb7d5),
    "6eef3650-3fc1-4c89-98ce-64a08e2959c4" => ~w(
      7d68367f-2088-4bda-8de1-b4cf6ceaf520 9e7b870b-5e3b-434f-9c00-87e8bcf59a22
      13c9df48-c8f2-4c7f-b46f-c249ec6a3240 c1dd4256-9cc1-4463-a4aa-55ac9ee0a544
      0fbb3403-9085-41cc-aa0a-a455d7e7b3aa),
    "a46007ac-39a6-407a-89d6-6091cadd2dde" => ~w(
      493c98ed-bd57-4959-aeae-9f4ed37ea6b4 52064fb2-5425-4bea-b824-91874638a369
      0bb5e753-24c5-4d0b-952b-1fb37c0bdb7f 0c4c1fb2-99f0-43e9-a650-a079ac77f3fa
      d7432046-31e9-4506-85c2-62de2e1c647c)
  }

  def up do
    for {id, title, description, cover} <- @renames do
      execute(fn ->
        repo().query!(
          "UPDATE lists SET title = $2, description = $3, cover_url = COALESCE($4, cover_url), updated_at = now() WHERE id = $1::uuid",
          [Ecto.UUID.dump!(id), title, description, cover]
        )
      end)
    end

    for {list_id, album_ids} <- @items, {album_id, position} <- Enum.with_index(album_ids, 1) do
      execute(fn ->
        # só entra se a lista e o álbum existem e a lista ainda não tem esse álbum
        repo().query!(
          """
          INSERT INTO list_items (id, list_id, album_id, position, inserted_at, updated_at)
          SELECT gen_random_uuid(), l.id, a.id, $3, now(), now()
          FROM lists l JOIN albums a ON a.id = $2::uuid
          WHERE l.id = $1::uuid
            AND NOT EXISTS (SELECT 1 FROM list_items i WHERE i.list_id = l.id AND (i.album_id = a.id OR i.position = $3))
          """,
          [Ecto.UUID.dump!(list_id), Ecto.UUID.dump!(album_id), position]
        )
      end)
    end

    execute(fn ->
      repo().query!(
        "UPDATE lists l SET items_count = (SELECT count(*) FROM list_items i WHERE i.list_id = l.id) WHERE l.id = ANY($1)",
        [Enum.map(Map.keys(@items), &Ecto.UUID.dump!/1)]
      )
    end)
  end

  def down, do: :ok
end

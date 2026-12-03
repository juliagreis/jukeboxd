defmodule Jukeboxd.LibraryTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.{Library, Repo}
  alias Jukeboxd.Library.DiaryEntry

  setup do
    %{user: user_fixture(), album: album_fixture()}
  end

  defp today, do: NaiveDateTime.to_date(NaiveDateTime.local_now())

  test "favoritar é idempotente e pode ser desfeito", %{user: user, album: album} do
    assert {:ok, _} = Library.add_favorite(user, album.id)
    assert {:ok, _} = Library.add_favorite(user, album.id)
    assert [%{artist: %{name: "Artista"}}] = Library.list_favorites(user.id)
    assert Library.favorited?(user.id, album.id)

    assert {:ok, _} = Library.remove_favorite(user, album.id)
    refute Library.favorited?(user.id, album.id)
    assert {:error, :not_found} = Library.add_favorite(user, "abc")
  end

  test "diário usa hoje como padrão e aceita reescuta", %{user: user, album: album} do
    assert {:ok, %{entry: %{listened_on: date}, rating: nil}} =
             Library.log_entry(user, album.id, %{"note" => "Boa"})

    assert date == today()
    assert {:ok, _} = Library.log_entry(user, album.id, %{"listened_on" => "2024-01-02"})
    assert [first, second] = Library.list_diary(user.id)
    assert Date.after?(first.entry.listened_on, second.entry.listened_on)
  end

  test "diário recusa amanhã, data inválida e nota longa, em português", %{
    user: user,
    album: album
  } do
    tomorrow = Date.to_iso8601(Date.add(today(), 1))

    for {attrs, field, message} <- [
          {%{"listened_on" => tomorrow}, :listened_on, "não pode estar no futuro"},
          {%{"listened_on" => "-9999-01-01"}, :listened_on, "deve ser de 1900 em diante"},
          {%{"listened_on" => "abc"}, :listened_on, "valor inválido"},
          {%{"note" => String.duplicate("a", 1001)}, :note, "deve ter até 1000 caracteres"}
        ] do
      assert {:error, changeset} = Library.log_entry(user, album.id, attrs)
      assert errors_on(changeset) == %{field => [message]}
    end

    assert Library.list_diary(user.id) == []
  end

  test "apagar diário: alheio é forbidden, inexistente é not_found", %{user: user, album: album} do
    {:ok, %{entry: entry}} = Library.log_entry(user, album.id, %{})

    assert {:error, :forbidden} = Library.delete_entry(user_fixture(), entry.id)
    assert Repo.get(DiaryEntry, entry.id)
    assert {:error, :not_found} = Library.delete_entry(user, Ecto.UUID.generate())
    assert {:error, :not_found} = Library.delete_entry(user, "abc")
    assert {:ok, _} = Library.delete_entry(user, entry.id)
  end

  test "contadores batem com as listas, sem limite de 100", %{user: user, album: album} do
    for _ <- 1..101, do: {:ok, _} = Library.log_entry(user, album.id, %{})
    {:ok, _} = Library.add_favorite(user, album.id)
    {:ok, _} = Jukeboxd.Lists.create_list(user, %{"title" => "Lista"})
    {:ok, _} = Jukeboxd.Reviews.create_review(user, album.id, %{"body" => "Bom", "rating" => 4})

    assert Library.counts(user.id) == %{diary: 101, favorites: 1, lists: 1, reviews: 1}
    assert length(Library.list_diary(user.id)) == 101
  end
end

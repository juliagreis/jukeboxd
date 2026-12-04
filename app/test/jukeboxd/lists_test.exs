defmodule Jukeboxd.ListsTest do
  use Jukeboxd.DataCase, async: true

  alias Jukeboxd.Lists

  setup do
    user = user_fixture()
    {:ok, list} = Lists.create_list(user, %{"title" => " Chuva ", "description" => "Dias cinza"})
    %{user: user, list: list}
  end

  test "cria, edita e apaga", %{user: user, list: list} do
    assert list.title == "Chuva"
    assert list.user.id == user.id
    assert {:ok, %{title: "Sol"}} = Lists.update_list(user, list.id, %{"title" => "Sol"})
    assert {:ok, _} = Lists.delete_list(user, list.id)
    assert {:error, :not_found} = Lists.fetch_list(list.id)
  end

  test "valida título e descrição e ignora user_id", %{user: user, list: list} do
    for attrs <- [
          %{"title" => "  "},
          %{"title" => String.duplicate("a", 101)},
          %{"title" => "Ok", "description" => String.duplicate("a", 1001)}
        ] do
      assert {:error, %Ecto.Changeset{}} = Lists.create_list(user, attrs)
    end

    other = user_fixture()

    assert {:ok, list} =
             Lists.update_list(user, list.id, %{"title" => "X", "user_id" => other.id})

    assert list.user_id == user.id
    assert {:error, changeset} = Lists.update_list(user, list.id, %{"title" => ""})
    assert %{title: ["não pode ficar em branco"]} = errors_on(changeset)
  end

  test "álbuns ficam na ordem de entrada, sem repetir", %{user: user, list: list} do
    albums = for title <- ["C", "A", "B"], do: album_fixture(%{title: title})
    for album <- albums, do: {:ok, _} = Lists.add_album(user, list.id, album.id)
    assert {:ok, list} = Lists.add_album(user, list.id, hd(albums).id)
    assert Enum.map(list.items, & &1.album.title) == ["C", "A", "B"]
    assert hd(list.items).album.artist.name == "Artista"

    assert {:ok, list} = Lists.remove_album(user, list.id, hd(albums).id)
    assert Enum.map(list.items, & &1.album.title) == ["A", "B"]
  end

  test "lista alheia é forbidden em toda escrita", %{list: list} do
    other = user_fixture()
    album = album_fixture()

    assert {:error, :forbidden} = Lists.fetch_owned_list(other, list.id)
    assert {:error, :forbidden} = Lists.update_list(other, list.id, %{"title" => "X"})
    assert {:error, :forbidden} = Lists.delete_list(other, list.id)
    assert {:error, :forbidden} = Lists.add_album(other, list.id, album.id)
    assert {:error, :forbidden} = Lists.remove_album(other, list.id, album.id)
    assert {:ok, %{title: "Chuva", items: []}} = Lists.fetch_list(list.id)
  end

  test "id inválido é not_found e a busca usa texto literal", %{user: user, list: list} do
    assert {:error, :not_found} = Lists.fetch_list("abc")
    assert {:error, :not_found} = Lists.add_album(user, list.id, "abc")
    assert [%{id: id}] = Lists.search_lists("cinza")
    assert id == list.id
    assert [] = Lists.search_lists("%")
    assert [_] = Lists.list_lists()
    assert [_] = Lists.list_lists_by_user(user.id)
    assert [] = Lists.list_lists_by_user(user_fixture().id)
  end

  test "tira o caractere nulo e aceita descrição vazia", %{user: user} do
    assert {:ok, list} = Lists.create_list(user, %{"title" => "A\0B", "description" => "\0"})
    assert list.title == "AB"
    assert list.description in [nil, ""]
    assert {:error, changeset} = Lists.create_list(user, %{"title" => "\0"})
    assert %{title: ["não pode ficar em branco"]} = errors_on(changeset)
    assert {:ok, list} = Lists.update_list(user, list.id, %{"title" => "C", "description" => ""})
    assert list.description in [nil, ""]
  end
end

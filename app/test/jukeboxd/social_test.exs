defmodule Jukeboxd.SocialTest do
  use Jukeboxd.DataCase, async: true

  import Ecto.Query

  alias Jukeboxd.{Library, Repo, Reviews, Social}
  alias Jukeboxd.Library.DiaryEntry
  alias Jukeboxd.Reviews.Review

  setup do
    %{ana: user_fixture(), bia: user_fixture(), album: album_fixture()}
  end

  test "seguir é idempotente e deixar de seguir também", %{ana: ana, bia: bia} do
    assert {:ok, %{id: id}} = Social.follow(ana, bia.handle)
    assert id == bia.id
    assert {:ok, _} = Social.follow(ana, bia.handle)
    assert Social.following?(ana.id, bia.id)
    refute Social.following?(bia.id, ana.id)
    assert Social.counts(bia.id) == %{followers: 1, following: 0}
    assert Social.counts(ana.id) == %{followers: 0, following: 1}

    assert {:ok, _} = Social.unfollow(ana, bia.handle)
    assert {:ok, _} = Social.unfollow(ana, bia.handle)
    refute Social.following?(ana.id, bia.id)
  end

  test "não segue a si mesmo nem handle inexistente ou malformado", %{ana: ana} do
    assert {:error, :self} = Social.follow(ana, ana.handle)
    assert {:error, :self} = Social.unfollow(ana, ana.handle)
    assert {:error, :not_found} = Social.follow(ana, "ninguem.aqui")
    assert {:error, :not_found} = Social.unfollow(ana, "x")
    assert {:error, :not_found} = Social.follow(ana, "../etc")
    assert {:error, :not_found} = Social.follow(ana, nil)
  end

  test "o banco recusa seguir a si mesmo", %{ana: ana} do
    assert_raise Ecto.ConstraintError, ~r/no_self_follow/, fn ->
      Repo.insert!(%Jukeboxd.Social.Follow{follower_id: ana.id, followed_id: ana.id})
    end
  end

  test "lista seguidores e seguindo", %{ana: ana, bia: bia} do
    cae = user_fixture()
    {:ok, _} = Social.follow(ana, bia.handle)
    {:ok, _} = Social.follow(cae, bia.handle)
    {:ok, _} = Social.follow(bia, ana.handle)

    assert [_, _] = Social.list_followers(bia.id)

    assert Enum.sort(Enum.map(Social.list_followers(bia.id), & &1.id)) ==
             Enum.sort([ana.id, cae.id])

    assert [%{id: id}] = Social.list_following(bia.id)
    assert id == ana.id
  end

  test "sugestões: quem não segue, sem ela mesma, mais seguidos primeiro", %{ana: ana, bia: bia} do
    cae = user_fixture()
    dani = user_fixture()
    eva = user_fixture()
    {:ok, _} = Social.follow(ana, bia.handle)
    {:ok, _} = Social.follow(bia, dani.handle)
    {:ok, _} = Social.follow(cae, dani.handle)
    {:ok, _} = Social.follow(cae, eva.handle)

    ids = Enum.map(Social.suggestions(ana, 3), & &1.id)
    assert hd(ids) == dani.id
    assert Enum.sort(ids) == Enum.sort([dani.id, cae.id, eva.id])
    refute ana.id in ids
    refute bia.id in ids
    assert [_] = Social.suggestions(ana, 1)
  end

  defp set_time(schema, id, seconds_ago) do
    at = DateTime.utc_now() |> DateTime.add(-seconds_ago) |> DateTime.truncate(:second)
    Repo.update_all(from(x in schema, where: x.id == ^id), set: [inserted_at: at])
  end

  test "feed só tem quem é seguido, em ordem decrescente, sem a anotação", %{
    ana: ana,
    bia: bia,
    album: album
  } do
    outra = user_fixture()
    {:ok, _} = Social.follow(ana, bia.handle)

    {:ok, %{entry: entry}} = Library.log_entry(bia, album.id, %{"note" => "segredo-do-diario"})

    {:ok, %{review: review}} =
      Reviews.create_review(bia, album.id, %{"body" => "boa", "rating" => 4})

    {:ok, _} = Reviews.create_review(outra, album.id, %{"body" => "de outra", "rating" => 3})
    {:ok, _} = Library.log_entry(ana, album.id, %{})

    set_time(DiaryEntry, entry.id, 100)
    set_time(Review, review.id, 10)

    assert [%{kind: :review, id: rid}, %{kind: :listen, id: eid} = listen] = Social.feed(ana, 20)
    assert rid == review.id
    assert eid == entry.id
    assert listen.rating == 4.0
    refute inspect(Social.feed(ana, 20)) =~ "segredo-do-diario"
    refute inspect(Social.feed(ana, 20)) =~ "de outra"
  end

  test "feed respeita o limite no total e por consulta", %{ana: ana, bia: bia, album: album} do
    {:ok, _} = Social.follow(ana, bia.handle)
    for _ <- 1..4, do: {:ok, _} = Library.log_entry(bia, album.id, %{})
    {:ok, _} = Reviews.create_review(bia, album.id, %{"body" => "boa", "rating" => 4})

    assert length(Social.feed(ana, 3)) == 3
    assert length(Social.feed(ana, 20)) == 5
  end

  test "quem deixa de ser seguido some do feed", %{ana: ana, bia: bia, album: album} do
    {:ok, _} = Social.follow(ana, bia.handle)
    {:ok, _} = Library.log_entry(bia, album.id, %{})
    assert [_] = Social.feed(ana, 20)
    {:ok, _} = Social.unfollow(ana, bia.handle)
    assert Social.feed(ana, 20) == []
  end
end

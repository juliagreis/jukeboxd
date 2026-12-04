defmodule Jukeboxd.Workers.RefreshCatalogWorker do
  @moduledoc "Atualiza periodicamente álbuns do MusicBrainz com `synced_at` ausente ou antigo."
  use Oban.Worker, queue: :catalog, max_attempts: 3

  import Ecto.Query, warn: false
  alias Jukeboxd.Catalog.{Album, Sync}
  alias Jukeboxd.Repo

  @stale_days 30
  @batch_size 20

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"mbid" => mbid}}) when is_binary(mbid) do
    case Sync.sync_release_group(mbid) do
      {:ok, _album} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  def perform(%Oban.Job{}) do
    cutoff = DateTime.utc_now() |> DateTime.add(-@stale_days * 86_400, :second)

    mbids =
      Repo.all(
        from(a in Album,
          where: not is_nil(a.mbid) and (is_nil(a.synced_at) or a.synced_at < ^cutoff),
          order_by: [asc_nulls_first: a.synced_at],
          limit: ^@batch_size,
          select: a.mbid
        )
      )

    Enum.each(mbids, fn mbid ->
      _ = Sync.sync_release_group(mbid)
    end)

    :ok
  end
end

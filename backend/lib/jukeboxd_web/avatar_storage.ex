defmodule JukeboxdWeb.AvatarStorage do
  @moduledoc """
  Guarda avatares na tabela `avatars` (o disco de hospedagens como o Render não persiste).
  A URL pública continua `/uploads/avatars/<uuid>.<ext>`, servida por `AvatarController`.
  """

  import Ecto.Query
  alias Jukeboxd.Repo

  @max_bytes 2_000_000
  @upload_prefix "/uploads/avatars/"
  @content_types %{"jpg" => "image/jpeg", "png" => "image/png", "webp" => "image/webp"}

  def store(%Plug.Upload{path: path}) do
    with {:ok, %{size: size}} when size <= @max_bytes <- File.stat(path),
         {:ok, contents} <- File.read(path),
         {:ok, extension} <- image_extension(contents) do
      id = Ecto.UUID.generate()

      Repo.insert_all("avatars", [
        %{
          id: Ecto.UUID.dump!(id),
          content_type: @content_types[extension],
          data: contents,
          inserted_at: DateTime.utc_now(:second)
        }
      ])

      {:ok, @upload_prefix <> id <> "." <> extension}
    else
      {:ok, %{size: _too_large}} -> {:error, :avatar_too_large}
      {:error, :invalid_avatar} -> {:error, :invalid_avatar}
      {:error, :enoent} -> {:error, :invalid_avatar}
      {:error, reason} when is_atom(reason) -> {:error, {:storage, reason}}
      {:error, _reason} -> {:error, :invalid_avatar}
    end
  end

  def store(_), do: {:error, :invalid_avatar}

  @doc "Devolve `{content_type, data}` do avatar pelo nome do arquivo, ou `nil`."
  def fetch(filename) do
    case id_from(filename) do
      {:ok, id} ->
        Repo.one(from(a in "avatars", where: a.id == ^id, select: {a.content_type, a.data}))

      _ ->
        nil
    end
  end

  def delete_old(@upload_prefix <> filename) do
    with {:ok, id} <- id_from(filename),
         do: Repo.delete_all(from(a in "avatars", where: a.id == ^id))

    :ok
  end

  def delete_old(_), do: :ok

  defp id_from(filename), do: filename |> Path.rootname() |> Ecto.UUID.dump()

  defp image_extension(<<0xFF, 0xD8, 0xFF, _::binary>>), do: {:ok, "jpg"}
  defp image_extension(<<137, 80, 78, 71, 13, 10, 26, 10, _::binary>>), do: {:ok, "png"}
  defp image_extension(<<"RIFF", _::binary-size(4), "WEBP", _::binary>>), do: {:ok, "webp"}
  defp image_extension(_), do: {:error, :invalid_avatar}
end

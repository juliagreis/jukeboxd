defmodule JukeboxdWeb.AvatarStorage do
  @moduledoc false

  @max_bytes 2_000_000
  @upload_prefix "/uploads/avatars/"

  def store(%Plug.Upload{path: path}) do
    with {:ok, %{size: size}} when size <= @max_bytes <- File.stat(path),
         {:ok, contents} <- File.read(path),
         {:ok, extension} <- image_extension(contents) do
      directory = Path.join(:code.priv_dir(:jukeboxd), "static/uploads/avatars")
      filename = Ecto.UUID.generate() <> "." <> extension
      destination = Path.join(directory, filename)

      with :ok <- File.mkdir_p(directory),
           :ok <- File.write(destination, contents, [:binary, :exclusive]) do
        {:ok, @upload_prefix <> filename}
      else
        {:error, reason} -> {:error, {:storage, reason}}
      end
    else
      {:ok, %{size: _too_large}} -> {:error, :avatar_too_large}
      {:error, :enoent} -> {:error, :invalid_avatar}
      {:error, reason} when is_atom(reason) -> {:error, {:storage, reason}}
      {:error, _reason} -> {:error, :invalid_avatar}
    end
  end

  def store(_), do: {:error, :invalid_avatar}

  def delete_old(url) when is_binary(url) do
    if String.starts_with?(url, @upload_prefix) do
      filename = Path.basename(url)
      directory = Path.join(:code.priv_dir(:jukeboxd), "static/uploads/avatars")
      File.rm(Path.join(directory, filename))
    end

    :ok
  end

  def delete_old(_), do: :ok

  defp image_extension(<<0xFF, 0xD8, 0xFF, _::binary>>), do: {:ok, "jpg"}
  defp image_extension(<<137, 80, 78, 71, 13, 10, 26, 10, _::binary>>), do: {:ok, "png"}
  defp image_extension(<<"RIFF", _::binary-size(4), "WEBP", _::binary>>), do: {:ok, "webp"}
  defp image_extension(_), do: {:error, :invalid_avatar}
end

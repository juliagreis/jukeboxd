defmodule JukeboxdWeb.FallbackController do
  @moduledoc """
  Traduz os retornos `{:error, ...}` dos contextos em respostas JSON.
  Usado pelos controllers via `action_fallback`.

  Formato dos erros:
    * validação (422): `{"errors": {"campo": ["mensagem"]}}`
    * demais:          `{"error": "mensagem"}`
  """

  use JukeboxdWeb, :controller

  require Logger

  def call(conn, {:error, %Ecto.Changeset{} = changeset}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: translate_errors(changeset)})
  end

  def call(conn, {:error, :not_found}) do
    conn |> put_status(:not_found) |> json(%{error: "Recurso não encontrado."})
  end

  def call(conn, {:error, :invalid_credentials}) do
    conn |> put_status(:unauthorized) |> json(%{error: "E-mail ou senha inválidos."})
  end

  def call(conn, {:error, :unauthorized}) do
    conn |> put_status(:unauthorized) |> json(%{error: "Faça login para continuar."})
  end

  def call(conn, {:error, :forbidden}) do
    conn |> put_status(:forbidden) |> json(%{error: "Você não tem permissão para fazer isso."})
  end

  def call(conn, {:error, :invalid_order}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: %{itemIds: ["deve conter exatamente os itens da lista"]}})
  end

  def call(conn, {:error, :invalid_avatar}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: %{avatar: ["envie uma imagem PNG, JPEG ou WebP válida"]}})
  end

  def call(conn, {:error, :avatar_too_large}) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: %{avatar: ["a imagem deve ter no máximo 2 MB"]}})
  end

  def call(conn, {:error, {:storage, _reason}}) do
    conn
    |> put_status(:internal_server_error)
    |> json(%{error: "Não foi possível salvar a imagem."})
  end

  def call(conn, {:error, {:http, 404}}) do
    conn |> put_status(:not_found) |> json(%{error: "Recurso não encontrado."})
  end

  def call(conn, {:error, {:http, _status}}) do
    conn
    |> put_status(:bad_gateway)
    |> json(%{error: "Falha ao consultar serviço externo."})
  end

  def call(conn, {:error, %{__exception__: true}}) do
    conn
    |> put_status(:bad_gateway)
    |> json(%{error: "Falha ao consultar serviço externo."})
  end

  def call(conn, {:error, :rate_limited}) do
    conn
    |> put_status(:too_many_requests)
    |> json(%{error: "Muitas tentativas. Tente novamente em breve."})
  end

  # Erros de integração com o MusicBrainz (timeout, falha de rede, resposta inválida).
  def call(conn, {:error, reason}) when reason in [:timeout, :closed, :econnrefused, :nxdomain] do
    conn
    |> put_status(:bad_gateway)
    |> json(%{error: "Falha ao consultar serviço externo."})
  end

  # Qualquer outro retorno inesperado é um erro nosso, não do serviço externo.
  def call(conn, {:error, reason}) do
    Logger.error(
      "Erro não tratado em #{inspect(conn.private[:phoenix_action])}: #{inspect(reason)}"
    )

    conn
    |> put_status(:internal_server_error)
    |> json(%{error: "Ocorreu um erro inesperado. Tente novamente."})
  end

  defp translate_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end

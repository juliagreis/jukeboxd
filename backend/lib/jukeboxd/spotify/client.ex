defmodule Jukeboxd.Spotify.Client do
  @moduledoc false
  @behaviour Jukeboxd.Spotify

  @token_url "https://accounts.spotify.com/api/token"
  @api_url "https://api.spotify.com/v1"

  @impl true
  def token(form) do
    {id, secret} = Jukeboxd.Spotify.credentials()

    case Req.post(@token_url,
           form: form,
           auth: {:basic, "#{id}:#{secret}"},
           receive_timeout: 10_000,
           retry: false
         ) do
      {:ok, %{status: 200, body: %{"access_token" => _} = body}} -> {:ok, body}
      {:ok, %{status: 400, body: %{"error" => "invalid_grant"}}} -> {:error, :invalid_grant}
      {:ok, %{status: status}} -> {:error, {:http, status}}
      # só o motivo; a requisição (com credenciais) nunca é devolvida
      {:error, %{__exception__: true} = e} -> {:error, Exception.message(e)}
      {:error, _} -> {:error, :request_failed}
    end
  end

  @impl true
  def get(path, access_token, params) do
    case Req.get(@api_url <> path,
           params: params,
           auth: {:bearer, access_token},
           receive_timeout: 10_000,
           retry: false
         ) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status}} -> {:error, {:http, status}}
      {:error, _} -> {:error, :request_failed}
    end
  end
end

defmodule JukeboxdWeb.ErrorJSON do
  @moduledoc """
  Renderiza erros não tratados pelos controllers (rota inexistente, corpo grande demais,
  JSON inválido, falha interna) no mesmo formato `{"error": "mensagem"}` da API.
  """

  @messages %{
    400 => "Requisição inválida.",
    401 => "Faça login para continuar.",
    403 => "Você não tem permissão para fazer isso.",
    404 => "Recurso não encontrado.",
    405 => "Método não permitido.",
    413 => "O arquivo enviado é grande demais.",
    415 => "Tipo de conteúdo não suportado.",
    422 => "Não foi possível processar os dados enviados.",
    429 => "Muitas tentativas. Aguarde um pouco e tente novamente.",
    500 => "O servidor encontrou um problema. Tente novamente em instantes."
  }

  def render(template, _assigns) do
    fallback = Phoenix.Controller.status_message_from_template(template)

    message =
      with [code | _] <- String.split(template, "."),
           {status, _} <- Integer.parse(code) do
        Map.get(@messages, status, fallback)
      else
        _ -> fallback
      end

    %{error: message}
  end
end

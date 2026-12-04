defmodule JukeboxdWeb.CoreComponents do
  @moduledoc "Campo de formulário com rótulo, dica e mensagens de erro."
  use Phoenix.Component

  attr :field, Phoenix.HTML.FormField, required: true
  attr :label, :string, required: true
  attr :type, :string, default: "text"
  attr :hint, :string, default: nil
  attr :options, :list, default: [], doc: "opções do select"
  attr :prompt, :string, default: nil
  attr :rest, :global, include: ~w(autocomplete maxlength minlength max min placeholder required
       rows pattern)

  def input(assigns) do
    assigns =
      assigns
      |> assign(:describedby, describedby(assigns.field, assigns.hint))
      |> update(:field, &%{&1 | value: safe_value(&1.value)})

    ~H"""
    <div class="field">
      <label for={@field.id}>{@label}</label>
      <%= case @type do %>
        <% "textarea" -> %>
          <textarea
            id={@field.id}
            name={@field.name}
            aria-invalid={@field.errors != [] && "true"}
            aria-describedby={@describedby}
            {@rest}
          >{Phoenix.HTML.Form.normalize_value("textarea", @field.value)}</textarea>
        <% "select" -> %>
          <select
            id={@field.id}
            name={@field.name}
            aria-invalid={@field.errors != [] && "true"}
            aria-describedby={@describedby}
            {@rest}
          >
            <option :if={@prompt} value="">{@prompt}</option>
            {Phoenix.HTML.Form.options_for_select(@options, @field.value)}
          </select>
        <% _ -> %>
          <%!-- a senha digitada nunca volta para a página --%>
          <input
            type={@type}
            id={@field.id}
            name={@field.name}
            value={@type != "password" && Phoenix.HTML.Form.normalize_value(@type, @field.value)}
            aria-invalid={@field.errors != [] && "true"}
            aria-describedby={@describedby}
            {@rest}
          />
      <% end %>
      <span :if={@hint} class="field__hint" id={"#{@field.id}-hint"}>{@hint}</span>
      <span :if={@field.errors != []} class="field__error" id={"#{@field.id}-error"}>
        {Enum.map_join(@field.errors, ", ", fn {msg, _opts} -> msg end)}
      </span>
    </div>
    """
  end

  # campo enviado como lista ou mapa não pode ser mostrado de volta
  defp safe_value(value) when is_list(value) or is_non_struct_map(value), do: nil
  defp safe_value(value), do: value

  defp describedby(field, hint) do
    cond do
      field.errors != [] and hint -> "#{field.id}-hint #{field.id}-error"
      field.errors != [] -> "#{field.id}-error"
      hint -> "#{field.id}-hint"
      true -> nil
    end
  end
end

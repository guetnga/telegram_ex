defmodule TelegramEx.Codegen.HTMLParser do
  @moduledoc "Parses the official https://core.telegram.org/bots/api HTML into the TelegramEx IR."
  alias TelegramEx.Codegen.{Field, Method, Parameter, Schema, Type}

  @doc "Parses a saved official documentation page. Unknown type/return syntax fails explicitly."
  def parse!(html) do
    document = Floki.parse_document!(html)
    [content] = Floki.find(document, "#dev_page_content")
    {_, _, children} = content

    sections = sections(children)

    type_sections =
      Enum.filter(sections, fn {name, _} -> Regex.match?(~r/^[A-Z][A-Za-z0-9]+$/, name) end)

    names = Enum.map(type_sections, &elem(&1, 0))

    types = Enum.map(type_sections, fn {name, nodes} -> parse_type(name, nodes, names) end)

    methods =
      sections
      |> Enum.filter(fn {name, _} -> Regex.match?(~r/^[a-z][A-Za-z0-9]*$/, name) end)
      |> Enum.map(fn {name, nodes} ->
        description = description(nodes)

        %Method{
          name: name,
          description: description,
          parameters: parameters(nodes),
          result: result!(description, names, name)
        }
      end)

    if types == [] or methods == [], do: raise(ArgumentError, "no Bot API definitions found")
    Schema.validate!(%Schema{types: types, methods: methods})
  end

  defp sections(children) do
    {sections, current} =
      Enum.reduce(children, {[], nil}, fn
        {"h4", _, _} = heading, {acc, current} ->
          acc = if current, do: [current | acc], else: acc
          {acc, {text(heading), []}}

        {tag, _, _}, {acc, current} when tag in ["h3", "h2"] ->
          {if(current, do: [current | acc], else: acc), nil}

        node, {acc, {name, nodes}} ->
          {acc, {name, [node | nodes]}}

        _, state ->
          state
      end)

    if(current, do: [current | sections], else: sections)
    |> Enum.reverse()
    |> Enum.map(fn {name, nodes} -> {name, Enum.reverse(nodes)} end)
  end

  defp parse_type(name, nodes, names) do
    fields =
      for row <- rows(nodes, "Field") do
        [field, type, description] = row

        %Field{
          name: field,
          type: parse_type!(type),
          description: description,
          required?: not String.starts_with?(description, "Optional"),
          literal: literal(field, description)
        }
      end

    variants =
      Floki.find(nodes, "ul > li > a")
      |> Enum.map(&text/1)
      |> Enum.filter(&(&1 in names))
      |> Enum.uniq()

    type =
      cond do
        name == "InputFile" -> :input_file
        fields != [] -> nil
        variants != [] -> {:union, Enum.map(variants, &{:ref, &1})}
        String.contains?(description(nodes), "holds no information") -> nil
        true -> raise ArgumentError, "missing fields or variants for #{name}"
      end

    %Type{name: name, description: description(nodes), fields: fields, type: type}
  end

  defp parameters(nodes) do
    for row <- rows(nodes, "Parameter") do
      [name, type, required, description] = row

      unless required in ["Yes", "Optional"],
        do: raise(ArgumentError, "unknown parameter requirement: #{required}")

      %Parameter{
        name: name,
        type: parse_type!(type),
        description: description,
        required?: required == "Yes"
      }
    end
  end

  defp rows(nodes, header) do
    nodes
    |> Floki.find("table")
    |> Enum.filter(fn table ->
      table |> Floki.find("th") |> Enum.map(&text/1) |> List.first() == header
    end)
    |> Enum.flat_map(&Floki.find(&1, "tbody > tr"))
    |> Enum.map(fn row -> row |> Floki.find("td") |> Enum.map(&text/1) end)
  end

  @doc "Parses Telegram's type-column grammar, including nested arrays and alternatives."
  def parse_type!(value) do
    value = String.trim(value)

    cond do
      String.starts_with?(value, "Array of ") ->
        {:array, parse_type!(String.replace_prefix(value, "Array of ", ""))}

      Regex.match?(~r/ or | and |, /, value) ->
        {:union, value |> String.split(~r/,? or |,? and |, /) |> Enum.map(&parse_type!/1)}

      value == "Integer" ->
        :integer

      value in ["Float", "Float number"] ->
        :float

      value == "String" ->
        :string

      value == "Boolean" ->
        :boolean

      value == "True" ->
        {:literal, true}

      value == "False" ->
        {:literal, false}

      Regex.match?(~r/^[A-Z][A-Za-z0-9]+$/, value) ->
        {:ref, value}

      true ->
        raise ArgumentError, "unsupported Telegram type: #{inspect(value)}"
    end
  end

  defp result!(description, names, method) do
    # Restrict matching to return clauses, so references in the method's purpose
    # (e.g. an Update received before answering a query) cannot become its result.
    clauses =
      Regex.scan(
        ~r/(?:Returns?\b|returns?\b|On success\b|[A-Z][A-Za-z0-9]+ (?:is|are) returned)[^.]*\./,
        description
      )
      |> List.flatten()

    clauses = Enum.filter(clauses, &Regex.match?(~r/return|On success/i, &1))
    result_text = Enum.join(clauses, " ")
    refs = result_text |> String.split(~r/\W+/) |> Enum.filter(&(&1 in names)) |> Enum.uniq()

    expressions =
      Enum.map(refs, fn name ->
        array_pattern = Regex.compile!("[Aa]rray of (?:[A-Za-z]+ )?" <> name <> "\\b")

        if Regex.match?(array_pattern, result_text) do
          {:array, {:ref, name}}
        else
          {:ref, name}
        end
      end)

    expressions =
      if Regex.match?(~r/\bTrue\b/, result_text),
        do: expressions ++ [{:literal, true}],
        else: expressions

    expressions =
      if Regex.match?(~r/\bInt(?:eger)?\b/, result_text),
        do: expressions ++ [:integer],
        else: expressions

    expressions =
      if Regex.match?(~r/\bString\b/, result_text),
        do: expressions ++ [:string],
        else: expressions

    case Enum.uniq(expressions) do
      [] -> raise ArgumentError, "cannot infer result of #{method}: #{description}"
      [type] -> type
      types -> {:union, types}
    end
  end

  defp literal("date", "Always 0." <> _), do: 0

  defp literal(name, description) when name in ["type", "status", "source"] do
    case Regex.run(~r/(?:always|must be) [“"]?([a-z_]+)[”"]?/u, description) do
      [_, value] -> value
      _ -> nil
    end
  end

  defp literal(_, _), do: nil

  defp description(nodes),
    do: nodes |> Enum.filter(&match?({"p", _, _}, &1)) |> Enum.map_join("\n\n", &text/1)

  defp text(node),
    do: node |> Floki.text(sep: "") |> String.replace(~r/\s+/, " ") |> String.trim()
end

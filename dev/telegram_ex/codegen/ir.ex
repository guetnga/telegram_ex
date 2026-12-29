defmodule TelegramEx.Codegen.Field do
  @moduledoc "A Telegram object field. `wire_name` optionally preserves a legacy Elixir field name."
  @enforce_keys [:name, :type]
  defstruct [:name, :type, :wire_name, :literal, description: "", required?: false]
end

defmodule TelegramEx.Codegen.Parameter do
  @moduledoc "A Bot API request parameter."
  @enforce_keys [:name, :type]
  defstruct [:name, :type, description: "", required?: false]
end

defmodule TelegramEx.Codegen.Type do
  @moduledoc "A Telegram object, union alias, or opaque upload value."
  @enforce_keys [:name]
  defstruct [:name, :type, description: "", fields: []]
end

defmodule TelegramEx.Codegen.Method do
  @moduledoc "A Telegram method and its response type."
  @enforce_keys [:name, :result]
  defstruct [:name, :result, description: "", parameters: []]
end

defmodule TelegramEx.Codegen.Schema do
  @moduledoc """
  Source-independent intermediate representation of the Bot API.

  Type expressions are `:integer | :float | :string | :boolean`,
  `{:literal, true | false | String.t()}`, `{:ref, name}`,
  `{:array, expression}`, `{:union, [expression]}`, or `:input_file`.
  Optionality belongs to fields and parameters, not to their type expression.
  Parsers return this representation; generators accept only this representation.
  """
  defstruct types: [], methods: []

  @type expression ::
          :integer
          | :float
          | :string
          | :boolean
          | :input_file
          | {:literal, boolean() | String.t()}
          | {:ref, String.t()}
          | {:array, expression()}
          | {:union, [expression()]}

  @doc "Rejects duplicate names and unresolved references before writing any files."
  def validate!(%__MODULE__{} = schema) do
    names = Enum.map(schema.types, & &1.name)
    Enum.each(names, &identifier!(&1, ~r/^[A-Z][A-Za-z0-9]*$/))
    Enum.each(schema.methods, &identifier!(&1.name, ~r/^[a-z][A-Za-z0-9]*$/))
    unique!(Enum.map(names, &Macro.underscore/1))
    unique!(Enum.map(schema.methods, &Macro.underscore(&1.name)))
    unique!(names)
    unique!(Enum.map(schema.methods, & &1.name))

    Enum.each(schema.types, fn type ->
      Enum.each(type.fields, &identifier!(&1.name, ~r/^[a-z][a-z0-9_]*$/))
      unique!(Enum.map(type.fields, & &1.name))
      Enum.each(type.fields, &validate_expression!(&1.type, names))
      if type.type, do: validate_expression!(type.type, names)
    end)

    Enum.each(schema.methods, fn method ->
      Enum.each(method.parameters, &identifier!(&1.name, ~r/^[a-z][a-z0-9_]*$/))
      unique!(Enum.map(method.parameters, & &1.name))
      Enum.each(method.parameters, &validate_expression!(&1.type, names))
      validate_expression!(method.result, names)
    end)

    schema
  end

  defp identifier!(name, pattern) do
    unless Regex.match?(pattern, name),
      do: raise(ArgumentError, "invalid identifier #{inspect(name)}")
  end

  defp unique!(names) do
    if Enum.uniq(names) != names, do: raise(ArgumentError, "duplicate API names")
  end

  defp validate_expression!({:ref, name}, names) do
    unless name in names, do: raise(ArgumentError, "unknown Telegram type: #{name}")
  end

  defp validate_expression!({:array, type}, names), do: validate_expression!(type, names)

  defp validate_expression!({:union, types}, names) when types != [],
    do: Enum.each(types, &validate_expression!(&1, names))

  defp validate_expression!({:literal, value}, _) when is_boolean(value) or is_binary(value),
    do: :ok

  defp validate_expression!(type, _)
       when type in [:integer, :float, :string, :boolean, :input_file] do
    :ok
  end

  defp validate_expression!(type, _),
    do: raise(ArgumentError, "invalid IR type: #{inspect(type)}")
end

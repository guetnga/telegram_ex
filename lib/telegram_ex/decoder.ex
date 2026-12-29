defmodule TelegramEx.Decoder do
  @moduledoc "Recursive decoding driven by generated Telegram schema metadata."

  @doc "Decodes a primitive, reference, array, or polymorphic value."
  def decode(_type, nil), do: nil
  def decode({:ref, name}, value), do: module(name).from_map(value)
  def decode({:array, type}, values) when is_list(values), do: Enum.map(values, &decode(type, &1))

  def decode({:union, types}, value) do
    candidates =
      types
      |> Enum.flat_map(&expand/1)
      |> Enum.map(&{&1, score(&1, value)})
      |> Enum.reject(fn {_, score} -> score < 0 end)
      |> Enum.sort_by(fn {_, score} -> -score end)

    case candidates do
      [{type, _} | _] -> decode(type, value)
      [] -> raise ArgumentError, "no Telegram union variant matches #{inspect(value)}"
    end
  end

  def decode(_type, value), do: value

  @doc false
  def object(_module, nil), do: nil

  def object(module, value) when is_map(value) do
    fields =
      Enum.reduce(module.__fields__(), %{}, fn {name, wire, type, _, _}, acc ->
        if Atom.to_string(name) == wire do
          Map.put(acc, name, decode(type, Map.get(value, wire, Map.get(value, name))))
        else
          Map.put(acc, name, Map.fetch!(acc, String.to_existing_atom(wire)))
        end
      end)

    struct(module, fields)
  end

  defp expand({:ref, name} = type) do
    mod = module(name)
    Code.ensure_loaded!(mod)
    if function_exported?(mod, :__type__, 0), do: expand(mod.__type__()), else: [type]
  end

  defp expand({:union, types}), do: Enum.flat_map(types, &expand/1)
  defp expand(type), do: [type]

  defp score({:ref, name}, value) when is_map(value) do
    module(name).__fields__()
    |> Enum.reduce_while(0, fn {key, wire, _, required?, literal}, score ->
      field = Map.get(value, wire, Map.get(value, key))

      cond do
        required? and is_nil(field) -> {:halt, -1}
        not is_nil(literal) and field != literal -> {:halt, -1}
        not is_nil(literal) -> {:cont, score + 1000}
        not is_nil(field) -> {:cont, score + 1}
        true -> {:cont, score}
      end
    end)
  end

  defp score({:literal, expected}, value), do: if(value == expected, do: 1000, else: -1)
  defp score(:integer, value) when is_integer(value), do: 1
  defp score(:float, value) when is_number(value), do: 1
  defp score(:string, value) when is_binary(value), do: 1
  defp score(:boolean, value) when is_boolean(value), do: 1
  defp score(:input_file, value) when is_tuple(value) or is_binary(value), do: 1

  defp score({:array, type}, value) when is_list(value) do
    if Enum.all?(value, &(score(type, &1) >= 0)), do: 1, else: -1
  end

  defp score(_, _), do: -1

  defp module(name), do: Module.concat(TelegramEx.Types, name)
end

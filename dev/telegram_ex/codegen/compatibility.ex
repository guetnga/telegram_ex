defmodule TelegramEx.Codegen.Compatibility do
  @moduledoc "Explicit legacy field aliases for the manually designed TelegramEx handler API."
  alias TelegramEx.Codegen.Field

  def apply(schema) do
    %{schema | types: Enum.map(schema.types, &legacy_fields/1)}
  end

  defp legacy_fields(%{name: "Message"} = type) do
    field = %Field{
      name: "reply",
      wire_name: "reply_to_message",
      type: {:ref, "Message"},
      description: "TelegramEx compatibility alias for reply_to_message."
    }

    %{type | fields: type.fields ++ [field]}
  end

  defp legacy_fields(%{name: "CallbackQuery"} = type) do
    field = %Field{
      name: "message_thread_id",
      type: :integer,
      description:
        "Legacy TelegramEx field; Telegram normally supplies this on the attached message."
    }

    %{type | fields: type.fields ++ [field]}
  end

  defp legacy_fields(type), do: type
end

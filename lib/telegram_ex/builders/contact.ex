defmodule TelegramEx.Builder.Contact do
  @moduledoc """
  Builder for contact payloads.

  Builds `sendContact` payloads. See
  [Messages and Media](messages-and-media.md).
  """

  use TelegramEx.Builder

  @doc """
  Sets contact information with first name and phone number.
  """
  @spec contact(input(), String.t(), String.t()) :: Effect.t()
  def contact(input, name, phone) do
    input
    |> Builder.put_payload(:phone_number, phone)
    |> Builder.put_payload(:first_name, name)
  end

  @doc """
  Sets contact information with first name, last name, and phone number.
  """
  @spec contact(input(), String.t(), String.t(), String.t()) :: Effect.t()
  def contact(input, first_name, last_name, phone) do
    input
    |> Builder.put_payload(:phone_number, phone)
    |> Builder.put_payload(:first_name, first_name)
    |> Builder.put_payload(:last_name, last_name)
  end

  @doc """
  Sends the contact to the specified chat.
  """
  @spec send(input(), integer()) :: Effect.t()
  def send(input, id) do
    Builder.deliver(input, id, &BotAPI.send_contact/2)
  end
end

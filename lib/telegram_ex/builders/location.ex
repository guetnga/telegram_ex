defmodule TelegramEx.Builder.Location do
  @moduledoc """
  Builder for location payloads.

  Builds `sendLocation` payloads. See
  [Messages and Media](messages-and-media.md).
  """

  use TelegramEx.Builder

  @doc """
  Sets the geographic coordinates.
  """
  @spec coordinates(input(), float(), float()) :: Effect.t()
  def coordinates(input, lat, lng) do
    input
    |> Builder.put_payload(:latitude, lat)
    |> Builder.put_payload(:longitude, lng)
  end

  @doc """
  Sends the location to the specified chat.
  """
  @spec send(input(), integer()) :: Effect.t()
  def send(input, id) do
    Builder.deliver(input, id, &BotAPI.send_location/2)
  end
end

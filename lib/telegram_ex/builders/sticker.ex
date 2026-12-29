defmodule TelegramEx.Builder.Sticker do
  @moduledoc """
  Builder for sticker payloads.

  Supports Telegram file IDs, URLs, local files, and silent sends. See
  [Messages and Media](messages-and-media.md).
  """

  use TelegramEx.Builder

  @doc """
  Sets the sticker by Telegram file ID.
  """
  @spec id(input(), String.t()) :: Effect.t()
  def id(input, id) do
    Builder.put_payload(input, :sticker, id)
  end

  @doc """
  Sets the sticker from a URL.
  """
  @spec url(input(), String.t()) :: Effect.t()
  def url(input, url) do
    Builder.put_payload(input, :sticker, url)
  end

  @doc """
  Sets the sticker from a local file path.

  If the file cannot be read, the returned effect contains `{:file, reason}`.
  """
  @spec path(input(), String.t()) :: Effect.t()
  def path(input, path) do
    Builder.put_file_payload(input, :sticker, path)
  end

  @doc """
  Sends the sticker to the specified chat.
  """
  @spec send(input(), integer()) :: Effect.t()
  def send(input, id) do
    Builder.deliver(input, id, &BotAPI.send_sticker/2, :multipart)
  end
end

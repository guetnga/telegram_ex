defmodule TelegramEx.Builder.Photo do
  @moduledoc """
  Builder for photo payloads.

  Supports URLs, local file paths, captions, parse modes, and silent sends. See
  [Messages and Media](messages-and-media.md).
  """

  use TelegramEx.Builder

  @doc """
  Sets the photo from a URL.
  """
  @spec url(input(), String.t()) :: Effect.t()
  def url(input, url) do
    Builder.put_payload(input, :photo, url)
  end

  @doc """
  Sets the photo from a local file path.

  If the file cannot be read, the returned effect contains `{:file, reason}`.
  """
  @spec path(input(), String.t()) :: Effect.t()
  def path(input, path) do
    Builder.put_file_payload(input, :photo, path)
  end

  @doc """
  Sets the photo caption.
  """
  @spec caption(input(), String.t()) :: Effect.t()
  def caption(input, caption) do
    Builder.put_payload(input, :caption, caption)
  end

  @doc """
  Sets the photo caption with parse mode.
  """
  @spec caption(input(), String.t(), String.t()) :: Effect.t()
  def caption(input, caption, parse_mode) do
    input
    |> Builder.put_payload(:caption, caption)
    |> Builder.put_payload(:parse_mode, parse_mode)
  end

  @doc """
  Sends the photo to the specified chat.
  """
  @spec send(input(), integer()) :: Effect.t()
  def send(input, id) do
    Builder.deliver(input, id, &BotAPI.send_photo/2, :multipart)
  end
end

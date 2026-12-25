defmodule TelegramEx.Client do
  @moduledoc """
  Transport for `TelegramEx.BotAPI`.

      client = TelegramEx.Client.new("BOT_TOKEN")
      TelegramEx.BotAPI.send_message(client, chat_id: 123, text: "Hello")

  `:request` accepts a configured Req request (including a test adapter or proxy).
  `:base_url` supports a local Bot API server. `:format` is `:json` (default) or
  `:multipart`; uploads use Req's multipart values, for example `{bytes, filename: "image.jpg"}`.
  Nested structs are encoded as objects with nil fields omitted.
  """
  @derive {Inspect, except: [:token, :request]}
  @enforce_keys [:token]
  defstruct [:token, :request, base_url: "https://api.telegram.org", format: :json]

  @type t :: %__MODULE__{
          token: String.t(),
          request: Req.Request.t() | nil,
          base_url: String.t(),
          format: :json | :multipart
        }

  @spec new(String.t(), keyword()) :: t()
  def new(token, options \\ []) do
    options = Keyword.put_new_lazy(options, :request, &default_request/0)
    struct!(__MODULE__, Keyword.put(options, :token, token))
  end

  defp default_request do
    Application.get_env(:telegram_ex, :req_client) || ReqProxy.attach(Req.new())
  end

  @doc false
  def call(%__MODULE__{} = client, method, params, result, required) do
    missing = Enum.filter(required, &(not Keyword.has_key?(params, &1) or is_nil(params[&1])))

    if missing != [] do
      {:error, {:missing_parameters, missing}}
    else
      payload = params |> Map.new() |> encode()

      options =
        case client.format do
          :json ->
            [json: payload]

          :multipart ->
            [form_multipart: Enum.map(payload, fn {key, value} -> {key, multipart(value)} end)]
        end

      request = client.request || default_request()

      response =
        Req.post(
          request,
          [url: "#{String.trim_trailing(client.base_url, "/")}/bot#{client.token}/#{method}"] ++
            options
        )

      case response do
        {:ok, %{status: 200, body: %{"ok" => true, "result" => value}}} ->
          {:ok, TelegramEx.Decoder.decode(result, value)}

        {:ok, %{body: %{"ok" => false} = body}} ->
          {:error, TelegramEx.Error.from_body(body)}

        {:ok, response} ->
          {:error, {:unexpected_response, response.status, response.body}}

        {:error, reason} ->
          {:error, reason}
      end
    end
  end

  defp encode(%TelegramEx.Types.Message{} = value),
    do: value |> Map.from_struct() |> Map.delete(:reply) |> encode()

  defp encode(%_{} = value), do: value |> Map.from_struct() |> encode()

  defp encode(value) when is_map(value) do
    value
    |> Enum.reject(fn {_, value} -> is_nil(value) end)
    |> Map.new(fn {key, value} -> {key, encode(value)} end)
  end

  defp encode(value) when is_list(value), do: Enum.map(value, &encode/1)
  defp encode(value), do: value

  defp multipart(value) when is_map(value) or is_list(value), do: Jason.encode!(value)
  defp multipart(value) when is_boolean(value) or is_float(value), do: to_string(value)
  defp multipart(value), do: value
end

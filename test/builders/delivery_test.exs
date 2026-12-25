defmodule TelegramEx.DeliveryTest do
  use ExUnit.Case, async: true

  alias TelegramEx.Builder.{Document, Message}
  alias TelegramEx.{Client, Effect, Error}

  defp context do
    adapter = fn request ->
      path = request.url.path

      body =
        case path do
          "/bottest/sendDocument" ->
            send(self(), {path, IO.iodata_to_binary(Enum.to_list(request.body))})
            %{"ok" => true, "result" => %{"message_id" => 1}}

          _ ->
            params = Jason.decode!(request.body)
            send(self(), {path, params})

            case params do
              %{"text" => "fail"} -> %{"ok" => false, "error_code" => 400}
              %{"callback_query_id" => _} -> %{"ok" => true, "result" => true}
              _ -> %{"ok" => true, "result" => %{"message_id" => 2}}
            end
        end

      {request, Req.Response.new(status: 200, body: body)}
    end

    %{client: Client.new("test", request: Req.new(adapter: adapter)), message_thread_id: 17}
  end

  test "acknowledging a callback preserves the message and topic" do
    effect =
      context()
      |> Message.text("hello")
      |> Message.answer_callback_query(%TelegramEx.Types.CallbackQuery{id: "q"})
      |> Message.send(42)

    assert :ok = Effect.to_result(effect)
    assert_received {"/bottest/answerCallbackQuery", %{"callback_query_id" => "q"}}

    assert_received {"/bottest/sendMessage",
                     %{"text" => "hello", "chat_id" => 42, "message_thread_id" => 17}}
  end

  @tag :tmp_dir
  test "multipart uploads encode nested options and leave the shared client unchanged", %{
    tmp_dir: dir
  } do
    path = Path.join(dir, "note.txt")
    File.write!(path, "payload contents")
    ctx = context()

    effect =
      ctx |> Document.path(path) |> Document.silent() |> Document.reply_to(3) |> Document.send(42)

    assert :ok = Effect.to_result(effect)
    assert effect.ctx.client == ctx.client
    assert_received {"/bottest/sendDocument", body}
    assert body =~ ~s(filename="note.txt")
    assert body =~ "payload contents"
    assert body =~ ~s({"message_id":3})
    assert body =~ "true"
  end

  test "Telegram errors stop subsequent deliveries" do
    effect = context() |> Message.text("fail") |> Message.send(42) |> Message.send(43)
    assert {:error, %Error{code: 400}} = Effect.to_result(effect)
    assert_received {"/bottest/sendMessage", %{"chat_id" => 42}}
    refute_received {"/bottest/sendMessage", %{"chat_id" => 43}}
  end
end

defmodule TelegramEx.BotAPITest do
  use ExUnit.Case, async: true
  alias TelegramEx.{BotAPI, Client, Types}

  @message %{
    "message_id" => 1,
    "date" => 10,
    "chat" => %{"id" => 42, "type" => "private"},
    "from" => %{"id" => 2, "is_bot" => false, "first_name" => "Ada"},
    "photo" => [%{"file_id" => "abc"}],
    "document" => %{"file_id" => "xyz"}
  }

  defp client(body) do
    adapter = fn request ->
      send(self(), {request.url.path, Jason.decode!(request.body)})
      {request, Req.Response.new(status: 200, body: body)}
    end

    Client.new("test", request: Req.new(adapter: adapter))
  end

  test "polling decodes arrays and nested objects, preserving false and missing values" do
    client =
      client(%{
        "ok" => true,
        "result" => [
          %{"update_id" => 3, "message" => Map.put(@message, "reply_to_message", @message)}
        ]
      })

    assert {:ok, [%Types.Update{message: message}]} = BotAPI.get_updates(client)

    assert %Types.Message{
             from: %Types.User{is_bot: false},
             chat: %Types.Chat{id: 42},
             photo: [%Types.PhotoSize{}],
             document: %Types.Document{},
             text: nil,
             reply: %Types.Message{}
           } = message

    assert message.reply == message.reply_to_message
  end

  test "polymorphic objects use their discriminator" do
    assert %Types.ChatMemberMember{user: %Types.User{}} =
             Types.ChatMember.from_map(%{"status" => "member", "user" => @message["from"]})

    assert %Types.InaccessibleMessage{} =
             Types.MaybeInaccessibleMessage.from_map(Map.put(@message, "date", 0))

    assert %Types.Message{} = Types.MaybeInaccessibleMessage.from_map(@message)
  end

  test "generated calls encode parameters and decode both branches of an edit" do
    client = client(%{"ok" => true, "result" => @message})
    assert {:error, {:missing_parameters, [:text]}} = BotAPI.send_message(client, chat_id: 42)

    assert {:ok, %Types.Message{}} =
             BotAPI.send_message(client,
               chat_id: 42,
               text: "hi",
               reply_parameters: %Types.ReplyParameters{message_id: 1}
             )

    assert_received {"/bottest/sendMessage", %{"text" => "hi", "reply_parameters" => reply}}
    assert reply == %{"message_id" => 1}
    assert {:ok, %Types.Message{}} = BotAPI.edit_message_text(client, text: "hi")

    assert {:ok, true} =
             BotAPI.edit_message_text(client(%{"ok" => true, "result" => true}), text: "hi")

    assert {:error, %TelegramEx.Error{code: 400}} =
             BotAPI.close(client(%{"ok" => false, "error_code" => 400}))
  end
end

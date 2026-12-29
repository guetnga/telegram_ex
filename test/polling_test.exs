defmodule TelegramEx.PollingTest do
  use ExUnit.Case, async: false

  alias TelegramEx.Server
  alias TelegramEx.Types.{CallbackQuery, Chat, Message}

  def handle_message(message, ctx), do: notify({message, ctx.client})
  def handle_callback(query, _ctx), do: notify(query)

  defp notify(event) do
    send(Process.get(:observer), event)
    :ok
  end

  test "polling dispatches typed events and advances past unhandled updates" do
    observer = self()
    message = %{"message_id" => 1, "date" => 10, "chat" => %{"id" => 42, "type" => "private"}}

    updates = [
      %{"update_id" => 7, "message" => message},
      %{"update_id" => 8, "callback_query" => %{"id" => "q", "message" => message}},
      %{"update_id" => 9}
    ]

    adapter = fn request ->
      Process.put(:observer, observer)
      params = Jason.decode!(request.body)
      send(observer, {request.url.path, params})

      result =
        case params do
          %{"commands" => []} -> true
          %{"offset" => 0} -> updates
          %{"offset" => _} -> exit(:normal)
        end

      {request, Req.Response.new(status: 200, body: %{"ok" => true, "result" => result})}
    end

    for {key, value} <- [{:req_client, Req.new(adapter: adapter)}, {__MODULE__, "test"}] do
      previous = Application.fetch_env(:telegram_ex, key)

      on_exit(fn ->
        case previous do
          {:ok, old} -> Application.put_env(:telegram_ex, key, old)
          :error -> Application.delete_env(:telegram_ex, key)
        end
      end)

      Application.put_env(:telegram_ex, key, value)
    end

    assert {:ok, state, {:continue, :start_polling}} = Server.init({__MODULE__, __MODULE__, []})
    client = state.client
    assert_received {"/bottest/setMyCommands", %{"commands" => []}}
    assert {:noreply, ^state} = Server.handle_continue(:start_polling, state)
    assert_receive {"/bottest/getUpdates", %{"offset" => 0}}, 1000
    assert_receive {%Message{chat: %Chat{id: 42}}, ^client}, 1000
    assert_receive %CallbackQuery{id: "q", message: %Message{chat: %Chat{id: 42}}}, 1000
    assert_receive {"/bottest/getUpdates", %{"offset" => 10}}, 1000
  end
end

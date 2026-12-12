defmodule Estuary.Pipeline.Worker do
  @moduledoc false

  use GenServer

  require Logger

  alias Estuary.Anchor.Account, as: AnchorAccount
  alias Estuary.Anchor.Event, as: AnchorEvent
  alias Estuary.Dispatcher
  alias Estuary.Envelope
  alias Estuary.Notification
  alias Estuary.Pipeline

  def start_link(opts), do: GenServer.start_link(__MODULE__, :ok, opts)

  @impl true
  def init(:ok), do: {:ok, %{}}

  @impl true
  def handle_cast({:process, kind, context, value}, state) do
    try do
      kind
      |> build(context, value, Pipeline.program())
      |> Envelope.new()
      |> Dispatcher.broadcast()
    rescue
      error ->
        Logger.error(
          "Dropped #{kind} notification: " <> Exception.format(:error, error, __STACKTRACE__)
        )
    end

    {:noreply, state}
  end

  defp build(:account, context, value, program) do
    Notification.Account.from_json(program.account_notifications, context, value)
    |> AnchorAccount.enrich_notification(program.idl)
  end

  defp build(:logs, context, value, program) do
    Notification.Logs.from_json(context, value)
    |> AnchorEvent.enrich_notification(program.idl)
  end

  defp build(:program, context, value, program) do
    Notification.Program.from_json(context, value)
    |> AnchorAccount.enrich_notification(program.idl)
  end
end

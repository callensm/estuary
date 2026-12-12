defmodule Estuary.Dispatcher do
  @moduledoc """
  Fans out each `Estuary.Envelope` to every running sink.

  A sink whose mailbox has grown past its `max_queue` is skipped and the event is counted
  as dropped for that sink. This bounds memory when a sink is slower than the incoming
  stream, instead of letting its mailbox grow without limit.
  """

  require Logger

  alias Estuary.Envelope

  @spec broadcast(Envelope.t()) :: :ok
  def broadcast(%Envelope{} = envelope) do
    Registry.dispatch(Estuary.SinkRegistry, :sink, fn entries ->
      for {pid, meta} <- entries do
        if overloaded?(pid, meta.max_queue) do
          record_drop(meta)
        else
          GenServer.cast(pid, {:event, envelope})
        end
      end
    end)

    :ok
  end

  defp overloaded?(pid, max_queue) do
    case Process.info(pid, :message_queue_len) do
      {:message_queue_len, len} -> len >= max_queue
      nil -> false
    end
  end

  defp record_drop(%{module: module, dropped: counter}) do
    :counters.add(counter, 1, 1)
    total = :counters.get(counter, 1)

    # Log the first drop and then every 1000th so an overloaded sink doesn't flood the log.
    if rem(total, 1000) == 1 do
      Logger.warning("Sink #{inspect(module)} is overloaded, #{total} event(s) dropped so far")
    end
  end
end

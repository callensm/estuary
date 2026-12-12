defmodule Estuary.Pipeline do
  @moduledoc """
  Parsing stage between the websocket client and the sinks.

  The websocket process only decodes the RPC frame and hands the notification to this
  pipeline. The expensive work (log parsing, Borsh decoding, JSON encoding) runs in a
  pool of workers, one per scheduler by default, so it no longer blocks the socket.

  Notifications are routed to a worker by a key (the transaction signature for logs, the
  account address for accounts), so notifications for the same key stay in order.
  Order across different keys is not guaranteed, which matches what the RPC provides.
  """

  alias Estuary.Config

  @type kind :: :account | :logs | :program

  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :supervisor
    }
  end

  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts) do
    program = Keyword.fetch!(opts, :program)
    partitions = Keyword.get(opts, :partitions, System.schedulers_online())

    :persistent_term.put({__MODULE__, :program}, program)

    PartitionSupervisor.start_link(
      name: __MODULE__,
      partitions: partitions,
      child_spec: Estuary.Pipeline.Worker
    )
  end

  @spec program() :: Config.program_config()
  def program(), do: :persistent_term.get({__MODULE__, :program})

  @spec submit(kind(), term(), map(), map()) :: :ok
  def submit(kind, key, context, value) do
    GenServer.cast(
      {:via, PartitionSupervisor, {__MODULE__, key}},
      {:process, kind, context, value}
    )
  end
end

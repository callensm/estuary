defmodule Estuary.Sink.Impl.Stdout do
  @behaviour Estuary.Sink

  alias Estuary.Envelope
  alias Estuary.Notification.Account
  alias Estuary.Notification.Logs
  alias Estuary.Notification.Program
  alias Estuary.Validation

  @rules %{
    "format" => [nullable: true, type: :string, in: ["json", "pretty"]]
  }

  @impl true
  def validate(opts), do: Validation.run(opts, @rules)

  @impl true
  def init(opts) do
    with :ok <- validate(opts) do
      {:ok, %{format: Map.get(opts, "format", "json")}}
    end
  end

  @impl true
  def handle_event(%Envelope{notification: notification}, %{format: "pretty"} = state) do
    IO.puts(pretty(notification))
    {:ok, state}
  end

  def handle_event(%Envelope{json: json}, state) do
    IO.puts(json)
    {:ok, state}
  end

  defp pretty(%Account{} = n), do: "[slot #{n.slot}] account #{n.pubkey} owner=#{n.owner}"

  defp pretty(%Logs{} = n) do
    "[slot #{n.slot}] logs #{n.signature} " <>
      "error=#{inspect(n.error)} invocations=#{length(n.invocations)}"
  end

  defp pretty(%Program{} = n), do: "[slot #{n.slot}] program account #{n.pubkey} owner=#{n.owner}"
end

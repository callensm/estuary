defmodule Estuary.Sink.Impl.Sqs do
  @behaviour Estuary.Sink

  alias Estuary.Envelope
  alias Estuary.Validation

  @max_batch 10

  @rules %{
    "queue_url" => [required: true, type: :string, url: true],
    "endpoint_url" => [nullable: true, type: :string, url: true],
    "region" => [nullable: true, type: :string]
  }

  @impl true
  def validate(opts), do: Validation.run(opts, @rules)

  @impl true
  def init(%{"queue_url" => queue_url} = opts) when is_binary(queue_url) do
    with :ok <- validate(opts), {:ok, request_opts} <- compile_request_opts(opts) do
      {:ok, %{queue_url: Map.fetch!(opts, "queue_url"), request_opts: request_opts}}
    end
  end

  @impl true
  def handle_event(%Envelope{json: message}, state) do
    state.queue_url
    |> ExAws.SQS.send_message(message)
    |> ExAws.request(state.request_opts)
    |> case do
      {:ok, _resp} -> {:ok, state}
      {:error, reason} -> {:error, reason, state}
    end
  end

  @impl true
  def handle_batch(envelopes, state) do
    envelopes
    |> Enum.chunk_every(@max_batch)
    |> Enum.reduce_while({:ok, state}, fn chunk, acc ->
      entries =
        chunk
        |> Enum.with_index()
        |> Enum.map(fn {envelope, idx} ->
          [id: Integer.to_string(idx), message_body: envelope.json]
        end)

      state.queue_url
      |> ExAws.SQS.send_message_batch(entries)
      |> ExAws.request(state.request_opts)
      |> case do
        {:ok, _resp} -> {:cont, acc}
        {:error, reason} -> {:halt, {:error, reason, state}}
      end
    end)
  end

  defp compile_request_opts(opts) do
    with {:ok, endpoint_opts} <- endpoint_opts(Map.get(opts, "endpoint_url")) do
      request_opts = put_opt(endpoint_opts, :region, Map.get(opts, "region"))
      {:ok, request_opts}
    end
  end

  defp endpoint_opts(nil), do: {:ok, []}

  defp endpoint_opts(endpoint_url) do
    case URI.parse(endpoint_url) do
      %URI{scheme: scheme, host: host, port: port} when is_binary(scheme) and is_binary(host) ->
        {:ok, [scheme: scheme <> "://", host: host, port: port]}

      _ ->
        {:error, {:invalid_endpoint_url, endpoint_url}}
    end
  end

  defp put_opt(list, _key, nil), do: list
  defp put_opt(list, key, value), do: Keyword.put(list, key, value)
end

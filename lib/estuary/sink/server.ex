defmodule Estuary.Sink.Server do
  @moduledoc """
  Runs one sink. Handles delivery for it: optional batching, retry with backoff, and
  isolation of failures so one bad event never takes the sink down.

  Per-sink options (alongside the sink's own options in the config):

    * `max_queue` - mailbox length at which the dispatcher starts dropping events for this sink (default `10_000`)
    * `max_retries` - retries after the first failed attempt (default `3`)
    * `retry_base_ms` - first backoff delay, doubled on each retry up to 5s (default `100`)
    * `batch_size` - events per call to `handle_batch/2` (default `1`). Only used when the sink module implements `handle_batch/2`.
    * `batch_interval_ms` - flush a partial batch after this long (default `1000`)
  """

  use GenServer

  require Logger

  alias Estuary.Envelope

  @defaults %{
    batch_interval_ms: 1_000,
    batch_size: 1,
    max_queue: 10_000,
    max_retries: 3,
    retry_base_ms: 100
  }

  @max_backoff_ms 5_000

  @tuning_keys @defaults |> Map.keys() |> Enum.map(&Atom.to_string/1)

  def start_link({module, opts}) do
    GenServer.start_link(__MODULE__, {module, opts})
  end

  @impl true
  def init({module, opts}) do
    # Trap exists so terminate/2 runs on shutdown.
    # Pending batches are flushed and connections are closed.
    Process.flag(:trap_exit, true)

    # The tuning keys belong to the server, so the sink never sees or validates them.
    case module.init(Map.drop(opts, @tuning_keys)) do
      {:ok, state} ->
        settings = settings(module, opts)
        dropped = :counters.new(1, [:atomics])

        {:ok, _} =
          Registry.register(Estuary.SinkRegistry, :sink, %{
            module: module,
            max_queue: settings.max_queue,
            dropped: dropped
          })

        {:ok, %{module: module, state: state, settings: settings, buffer: [], timer: nil}}

      {:error, reason} ->
        Logger.error("Sink #{inspect(module)} failed to start: #{inspect(reason)}")
        {:stop, reason}
    end
  end

  @impl true
  def handle_cast({:event, %Envelope{} = envelope}, %{settings: %{batch_size: size}} = s)
      when size > 1 do
    s = %{s | buffer: [envelope | s.buffer]}

    if length(s.buffer) >= size do
      {:noreply, flush(s)}
    else
      {:noreply, ensure_timer(s)}
    end
  end

  def handle_cast({:event, %Envelope{} = envelope}, s), do: {:noreply, deliver([envelope], s)}

  @impl true
  def handle_info(:flush, s), do: {:noreply, flush(%{s | timer: nil})}
  def handle_info({:EXIT, _pid, reason}, s), do: {:stop, reason, s}
  def handle_info(_message, s), do: {:noreply, s}

  @impl true
  def terminate(_reason, %{module: module} = s) do
    s = flush(s)

    if function_exported?(module, :terminate, 1) do
      module.terminate(s.state)
    end

    :ok
  end

  defp settings(module, opts) do
    config =
      Map.new(@defaults, fn {key, default} ->
        {key, fetch_int(opts, Atom.to_string(key), default)}
      end)

    if Code.ensure_loaded?(module) and function_exported?(module, :handle_batch, 2) do
      config
    else
      %{config | batch_size: 1}
    end
  end

  defp fetch_int(opts, key, default) do
    case Map.get(opts, key) do
      nil ->
        default

      value when is_integer(value) and value >= 1 ->
        value

      other ->
        Logger.warning(
          "Ignoring invalid sink option #{key}: #{inspect(other)} (using #{default})"
        )

        default
    end
  end

  defp ensure_timer(%{timer: nil, settings: %{batch_interval_ms: ms}} = s) do
    %{s | timer: Process.send_after(self(), :flush, ms)}
  end

  defp ensure_timer(s), do: s

  defp flush(%{buffer: []} = s), do: cancel_timer(s)

  defp flush(%{buffer: buffer} = s) do
    %{s | buffer: []} |> cancel_timer() |> then(&deliver(Enum.reverse(buffer), &1))
  end

  defp cancel_timer(%{timer: nil} = s), do: s

  defp cancel_timer(%{timer: ref} = s) do
    Process.cancel_timer(ref)
    %{s | timer: nil}
  end

  defp deliver(envelopes, %{module: module, settings: settings} = s) do
    call =
      if settings.batch_size > 1 do
        fn state -> module.handle_batch(envelopes, state) end
      else
        [envelope] = envelopes
        fn state -> module.handle_event(envelope, state) end
      end

    case attempt(call, s.state, 0, settings) do
      {:ok, new_state} ->
        %{s | state: new_state}

      {:error, reason, new_state} ->
        Logger.error(
          "Sink #{inspect(module)} dropped #{length(envelopes)} event(s): #{inspect(reason)}"
        )

        %{s | state: new_state}
    end
  end

  defp attempt(call, state, retries, settings) do
    case safe_call(call, state) do
      {:ok, _} = ok ->
        ok

      # The sink says retrying cannot help (e.g. an HTTP 4xx).
      {:error, {:permanent, reason}, new_state} ->
        {:error, reason, new_state}

      {:error, _reason, new_state} when retries < settings.max_retries ->
        Process.sleep(backoff(retries, settings.retry_base_ms))
        attempt(call, new_state, retries + 1, settings)

      {:error, reason, new_state} ->
        {:error, reason, new_state}
    end
  end

  # A sink that raises is treated as a permanent failure for that call. Retrying the same
  # bad input would just raise again.
  defp safe_call(call, state) do
    call.(state)
  rescue
    error -> {:error, {:permanent, Exception.message(error)}, state}
  end

  defp backoff(retries, base_ms) do
    min(base_ms * Integer.pow(2, retries), @max_backoff_ms)
  end
end

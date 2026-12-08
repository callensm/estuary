defmodule Estuary.Logs.Parser do
  alias Estuary.Logs.Invocation
  alias Estuary.Logs.Invocation.ComputeUnits

  @invoke_regex ~r/^Program (\w+) invoke \[(\d+)\]$/
  @consumed_regex ~r/^Program (\w+) consumed (\d+) of (\d+) compute units$/
  @success_regex ~r/^Program (\w+) success$/
  @failed_regex ~r/^Program (\w+) failed: (.+)$/
  @return_regex ~r/^Program return: (\w+) (.+)$/
  @log_prefix "Program log: "
  @data_prefix "Program data: "

  @spec parse_logs([String.t()]) :: [Invocation.t()]
  def parse_logs(logs) do
    {completed, dangling} = Enum.reduce(logs, {[], []}, &process_line/2)

    Enum.reduce(dangling, completed, fn frame, acc -> [finalize(frame) | acc] end)
    |> Enum.reverse()
  end

  @spec process_line(String.t(), {[Invocation.t()], [Invocation.t()]}) ::
          {[Invocation.t()], [Invocation.t()]}
  defp process_line(line, {completed, stack}) do
    cond do
      m = Regex.run(@invoke_regex, line) ->
        [_, program_id, depth] = m

        frame = %Invocation{
          program_id: program_id,
          depth: String.to_integer(depth)
        }

        {completed, [frame | stack]}

      m = Regex.run(@success_regex, line) ->
        [_, program_id] = m
        close_frame(completed, stack, program_id, :success)

      m = Regex.run(@failed_regex, line) ->
        [_, program_id, error] = m
        close_frame(completed, stack, program_id, {:failed, error})

      m = Regex.run(@consumed_regex, line) ->
        [_, _program_id, consumed, limit] = m

        stack =
          update_top(stack, fn inv ->
            %{
              inv
              | compute_units: %ComputeUnits{
                  consumed: String.to_integer(consumed),
                  limit: String.to_integer(limit)
                }
            }
          end)

        {completed, stack}

      m = Regex.run(@return_regex, line) ->
        [_, program_id, b64_data] = m

        stack =
          update_top(stack, fn inv ->
            %{inv | return_data: {program_id, b64_data}}
          end)

        {completed, stack}

      String.starts_with?(line, @data_prefix) ->
        b64_data = String.trim_leading(line, @data_prefix)

        stack =
          update_top(stack, fn inv ->
            %{inv | data: [b64_data | inv.data]}
          end)

        {completed, stack}

      String.starts_with?(line, @log_prefix) ->
        msg = String.trim_leading(line, @log_prefix)

        stack =
          update_top(stack, fn inv ->
            %{inv | logs: [msg | inv.logs]}
          end)

        {completed, stack}

      true ->
        {completed, stack}
    end
  end

  @spec close_frame([Invocation.t()], [Invocation.t()], String.t(), Invocation.status()) ::
          {[Invocation.t()], [Invocation.t()]}
  defp close_frame(completed, [top | rest], _program_id, status) do
    closed = finalize(%{top | status: status})

    case rest do
      [parent | grandparents] ->
        parent = %{parent | children: [closed | parent.children]}
        {completed, [parent | grandparents]}

      [] ->
        {[closed | completed], []}
    end
  end

  defp close_frame(completed, [], _program_id, _status), do: {completed, []}

  @spec finalize(Invocation.t()) :: Invocation.t()
  defp finalize(invocation) do
    %{
      invocation
      | logs: Enum.reverse(invocation.logs),
        data: Enum.reverse(invocation.data),
        children: Enum.reverse(invocation.children)
    }
  end

  @spec update_top([Invocation.t()], (Invocation.t() -> Invocation.t())) :: [Invocation.t()]
  defp update_top([top | rest], fun), do: [fun.(top) | rest]
  defp update_top([], _fun), do: []
end

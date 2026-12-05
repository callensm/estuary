defmodule Estuary.Logs.Invocation do
  @moduledoc """
  One frame in the program invocation tree, corresponding to a single
  `Program <id> invoke [depth]` ... `Program <id> success|failed` block.
  Nested (CPI) calls appear in `children`.
  """

  defmodule ComputeUnits do
    @type t :: %__MODULE__{
            consumed: non_neg_integer(),
            limit: pos_integer()
          }

    @derive Jason.Encoder
    @enforce_keys [:consumed, :limit]
    defstruct [:consumed, :limit]
  end

  @type return_data :: {program_id :: String.t(), data :: binary()}
  @type status :: :success | {:failed, reason :: String.t()}

  @type t :: %__MODULE__{
          program_id: String.t(),
          depth: non_neg_integer(),
          status: status() | nil,
          compute_units: ComputeUnits.t() | nil,
          logs: [String.t()],
          data: [binary()],
          anchor_events: [map()] | nil,
          return_data: return_data() | nil,
          children: [t()]
        }

  @derive Jason.Encoder
  @enforce_keys [:program_id, :depth]
  defstruct [
    :program_id,
    :depth,
    status: nil,
    compute_units: nil,
    logs: [],
    data: [],
    anchor_events: nil,
    return_data: nil,
    children: []
  ]
end

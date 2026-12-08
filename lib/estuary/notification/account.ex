defmodule Estuary.Notification.Account do
  @moduledoc """
  A single parsed `accountNotification` event.
  """

  @type t :: %__MODULE__{
          pubkey: String.t(),
          owner: String.t(),
          slot: non_neg_integer(),
          space: non_neg_integer(),
          data: {String.t() | nil, String.t()},
          anchor_state: map() | nil
        }

  @derive Jason.Encoder
  @enforce_keys [:pubkey, :data, :owner, :slot, :space]
  defstruct [
    :pubkey,
    :owner,
    :slot,
    :space,
    :data,
    anchor_state: nil
  ]

  @spec from_json(String.t(), map(), map()) :: t()
  def from_json(pubkey, context, value) do
    %__MODULE__{
      pubkey: pubkey,
      data: Map.get(value, "data") |> List.to_tuple(),
      owner: Map.get(value, "owner"),
      slot: Map.get(context, "slot"),
      space: Map.get(value, "space")
    }
  end
end

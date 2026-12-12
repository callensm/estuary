defmodule Estuary.Envelope do
  @moduledoc """
  A parsed notification together with its JSON encoding.

  The pipeline builds one envelope per notification, so the payload is serialized
  a single time and every sink reuses `json` instead of encoding it again.
  """

  alias Estuary.Notification.Account
  alias Estuary.Notification.Logs
  alias Estuary.Notification.Program

  @type notification :: Account.t() | Logs.t() | Program.t()

  @type t :: %__MODULE__{notification: notification(), json: binary()}

  @enforce_keys [:notification, :json]
  defstruct [:notification, :json]

  @spec new(notification()) :: t()
  def new(notif) do
    %__MODULE__{notification: notif, json: Jason.encode!(notif)}
  end
end

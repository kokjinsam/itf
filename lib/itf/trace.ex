defmodule ITF.Trace do
  @moduledoc "A validated ITF execution trace."

  alias ITF.State

  @enforce_keys [:metadata, :params, :vars, :states, :loop_index, :extensions]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          metadata: map(),
          params: [String.t()],
          vars: [String.t()],
          states: [State.t()],
          loop_index: non_neg_integer() | nil,
          extensions: map()
        }
end

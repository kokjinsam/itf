defmodule ITF.State do
  @moduledoc "A trace state with decoded declarations and untouched auxiliary fields."

  alias ITF.Value

  @enforce_keys [:metadata, :values, :extensions]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          metadata: map(),
          values: %{String.t() => Value.t()},
          extensions: map()
        }
end

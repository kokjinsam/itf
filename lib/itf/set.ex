defmodule ITF.Set do
  @moduledoc "An ITF set. Emitted order is retained but has no semantic meaning."
  @enforce_keys [:values]
  defstruct @enforce_keys
  @type t :: %__MODULE__{values: [ITF.Value.t()]}
end

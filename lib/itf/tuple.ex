defmodule ITF.Tuple do
  @moduledoc "An ordered ITF tuple, distinct from a sequence."
  @enforce_keys [:values]
  defstruct @enforce_keys
  @type t :: %__MODULE__{values: [ITF.Value.t()]}
end

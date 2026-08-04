defmodule ITF.Variant do
  @moduledoc "An ITF variant with a string tag and decoded payload."
  @enforce_keys [:tag, :value]
  defstruct @enforce_keys
  @type t :: %__MODULE__{tag: String.t(), value: ITF.Value.t()}
end

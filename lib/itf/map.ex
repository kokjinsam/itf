defmodule ITF.Map do
  @moduledoc "An ITF map whose arbitrary keys and emitted entry order are preserved."
  @enforce_keys [:entries]
  defstruct @enforce_keys
  @type t :: %__MODULE__{entries: [{ITF.Value.t(), ITF.Value.t()}]}
end

defmodule ITF.Unserializable do
  @moduledoc "The textual representation of an ITF value that could not be serialized."
  @enforce_keys [:representation]
  defstruct @enforce_keys
  @type t :: %__MODULE__{representation: String.t()}
end

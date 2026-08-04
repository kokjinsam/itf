defmodule ITF.Value do
  @moduledoc "Types produced when ITF expressions are decoded."

  @type t ::
          boolean()
          | String.t()
          | integer()
          | [t()]
          | %{String.t() => t()}
          | ITF.Tuple.t()
          | ITF.Set.t()
          | ITF.Map.t()
          | ITF.Variant.t()
          | ITF.Unserializable.t()
end

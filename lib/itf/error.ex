defmodule ITF.Error do
  @moduledoc "A source-aware, path-aware ITF decoding error."

  defexception [:source, :path, :reason]

  @type reason ::
          {:file_error, File.posix()}
          | :not_regular_file
          | {:input_too_large, pos_integer()}
          | :invalid_json
          | {:expected, :object | :array | :string | :integer}
          | :missing_field
          | :invalid_name
          | :duplicate_name
          | :overlapping_declaration
          | :missing_state_value
          | :invalid_loop_index
          | :invalid_bigint
          | :invalid_tuple
          | :invalid_set
          | :invalid_map
          | :invalid_map_entry
          | :invalid_variant
          | :invalid_unserializable
          | {:unknown_tag, String.t()}
          | :unsupported_number
          | :unsupported_null
          | {:max_depth_exceeded, pos_integer()}

  @type t :: %__MODULE__{
          source: :binary | Path.t(),
          path: [String.t() | non_neg_integer()],
          reason: reason()
        }

  @impl Exception
  def message(%__MODULE__{source: source, path: path, reason: reason}) do
    location = if path == [], do: "$", else: "$" <> Enum.map_join(path, "", &segment/1)
    "invalid ITF from #{inspect(source)} at #{location}: #{inspect(reason)}"
  end

  defp segment(value) when is_integer(value), do: "[#{value}]"
  defp segment(value), do: "[#{inspect(value)}]"
end

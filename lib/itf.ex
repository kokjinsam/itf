defmodule ITF do
  @moduledoc """
  Decodes Apalache ITF JSON into a path-validated `ITF.Trace`.

  This library consumes traces; it never executes Apalache.
  """

  alias ITF.Decoder
  alias ITF.Error

  @default_max_bytes 256 * 1024 * 1024
  @default_max_depth 256
  @supported_options [:max_bytes, :max_depth]

  @doc "Decodes an ITF JSON binary."
  @spec decode(binary(), keyword()) :: {:ok, ITF.Trace.t()} | {:error, Error.t()}
  def decode(input, options \\ [])

  def decode(input, options) when is_binary(input) do
    %{max_bytes: max_bytes, max_depth: max_depth} = validate_options!(options)

    with :ok <- check_size(input, max_bytes, :binary) do
      Decoder.decode(input, :binary, max_depth)
    end
  end

  def decode(_input, _options), do: raise(ArgumentError, "input must be a binary")

  @doc "Loads and decodes an ITF JSON file, following symlinks to regular files."
  @spec load(Path.t(), keyword()) :: {:ok, ITF.Trace.t()} | {:error, Error.t()}
  def load(path, options \\ [])

  def load(path, options) when is_binary(path) do
    %{max_bytes: max_bytes, max_depth: max_depth} = validate_options!(options)

    with {:ok, stat} <- stat(path),
         :ok <- regular(stat, path),
         :ok <- check_known_size(stat.size, max_bytes, path),
         {:ok, input} <- read(path),
         :ok <- check_size(input, max_bytes, path) do
      Decoder.decode(input, path, max_depth)
    end
  end

  def load(_path, _options), do: raise(ArgumentError, "path must be a binary")

  defp validate_options!(options) do
    if !Keyword.keyword?(options), do: raise(ArgumentError, "options must be a keyword list")

    keys = Keyword.keys(options)

    if length(keys) != length(Enum.uniq(keys)),
      do: raise(ArgumentError, "option keys must be unique")

    case keys -- @supported_options do
      [] -> :ok
      unknown -> raise ArgumentError, "unsupported options: #{inspect(unknown)}"
    end

    max_bytes = Keyword.get(options, :max_bytes, @default_max_bytes)
    max_depth = Keyword.get(options, :max_depth, @default_max_depth)
    validate_limit!(:max_bytes, max_bytes)
    validate_limit!(:max_depth, max_depth)
    %{max_bytes: max_bytes, max_depth: max_depth}
  end

  defp validate_limit!(_name, :infinity), do: :ok
  defp validate_limit!(_name, value) when is_integer(value) and value > 0, do: :ok
  defp validate_limit!(name, _value), do: raise(ArgumentError, "#{name} must be a positive integer or :infinity")

  defp stat(path) do
    case File.stat(path) do
      {:ok, stat} -> {:ok, stat}
      {:error, reason} -> {:error, %Error{source: path, path: [], reason: {:file_error, reason}}}
    end
  end

  defp regular(%File.Stat{type: :regular}, _path), do: :ok
  defp regular(_stat, path), do: {:error, %Error{source: path, path: [], reason: :not_regular_file}}

  defp read(path) do
    case File.read(path) do
      {:ok, input} -> {:ok, input}
      {:error, reason} -> {:error, %Error{source: path, path: [], reason: {:file_error, reason}}}
    end
  end

  defp check_known_size(_size, :infinity, _source), do: :ok
  defp check_known_size(size, limit, _source) when size <= limit, do: :ok
  defp check_known_size(_size, limit, source), do: too_large(source, limit)

  defp check_size(_input, :infinity, _source), do: :ok
  defp check_size(input, limit, _source) when byte_size(input) <= limit, do: :ok
  defp check_size(_input, limit, source), do: too_large(source, limit)

  defp too_large(source, limit), do: {:error, %Error{source: source, path: [], reason: {:input_too_large, limit}}}
end

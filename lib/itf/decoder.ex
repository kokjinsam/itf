defmodule ITF.Decoder do
  @moduledoc false

  alias ITF.Error
  alias ITF.Set
  alias ITF.State
  alias ITF.Trace
  alias ITF.Tuple
  alias ITF.Unserializable
  alias ITF.Variant

  @trace_fields ~w(#meta params vars states loop)
  @tag_reasons %{
    "#bigint" => :invalid_bigint,
    "#tup" => :invalid_tuple,
    "#set" => :invalid_set,
    "#map" => :invalid_map,
    "#unserializable" => :invalid_unserializable
  }

  def decode(input, source, max_depth) do
    case Jason.decode(input) do
      {:ok, json} -> decode_trace(json, source, max_depth)
      {:error, _error} -> error(source, [], :invalid_json)
    end
  end

  defp decode_trace(json, source, max_depth) when is_map(json) do
    with {:ok, metadata} <- metadata(json, source, []),
         {:ok, params} <- declarations(json, "params", false, source),
         {:ok, vars} <- declarations(json, "vars", true, source),
         :ok <- disjoint(params, vars, source),
         {:ok, states_json} <- states(json, source),
         {:ok, decoded_states} <- decode_states(states_json, params, vars, source, max_depth),
         {:ok, loop_index} <- loop(json, length(decoded_states), source) do
      {:ok,
       %Trace{
         metadata: metadata,
         params: params,
         vars: vars,
         states: decoded_states,
         loop_index: loop_index,
         extensions: Map.drop(json, @trace_fields)
       }}
    end
  end

  defp decode_trace(_json, source, _max_depth), do: error(source, [], {:expected, :object})

  defp metadata(container, source, path) do
    case Map.fetch(container, "#meta") do
      :error -> {:ok, %{}}
      {:ok, value} when is_map(value) -> {:ok, value}
      {:ok, _value} -> error(source, append(path, "#meta"), {:expected, :object})
    end
  end

  defp declarations(json, field, required, source) do
    case Map.fetch(json, field) do
      :error when required -> error(source, [field], :missing_field)
      :error -> {:ok, []}
      {:ok, names} when is_list(names) -> unique_names(names, field, source)
      {:ok, _value} -> error(source, [field], {:expected, :array})
    end
  end

  defp unique_names(names, field, source) do
    names
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, {[], MapSet.new()}}, fn {name, index}, {:ok, {acc, seen}} ->
      cond do
        not is_binary(name) -> {:halt, error(source, [field, index], :invalid_name)}
        MapSet.member?(seen, name) -> {:halt, error(source, [field, index], :duplicate_name)}
        true -> {:cont, {:ok, {[name | acc], MapSet.put(seen, name)}}}
      end
    end)
    |> case do
      {:ok, {reversed, _seen}} -> {:ok, Enum.reverse(reversed)}
      other -> other
    end
  end

  defp disjoint(params, vars, source) do
    params = MapSet.new(params)

    case Enum.find_index(vars, &MapSet.member?(params, &1)) do
      nil -> :ok
      index -> error(source, ["vars", index], :overlapping_declaration)
    end
  end

  defp states(json, source) do
    case Map.fetch(json, "states") do
      :error -> error(source, ["states"], :missing_field)
      {:ok, []} -> error(source, ["states"], {:expected, :array})
      {:ok, states} when is_list(states) -> {:ok, states}
      {:ok, _value} -> error(source, ["states"], {:expected, :array})
    end
  end

  defp decode_states(states, params, vars, source, max_depth) do
    states
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {state, index}, {:ok, acc} ->
      case decode_state(state, index, params, vars, source, max_depth) do
        {:ok, decoded} -> {:cont, {:ok, [decoded | acc]}}
        {:error, _error} = failure -> {:halt, failure}
      end
    end)
    |> case do
      {:ok, reversed} -> {:ok, Enum.reverse(reversed)}
      failure -> failure
    end
  end

  defp decode_state(state, index, params, vars, source, max_depth) when is_map(state) do
    path = ["states", index]
    required = if index == 0, do: params ++ vars, else: vars
    declared = vars ++ Enum.filter(params, &Map.has_key?(state, &1))

    with :ok <- required_values(state, required, source, path),
         {:ok, metadata} <- metadata(state, source, path),
         {:ok, values} <- decode_declared(state, declared, source, path, max_depth) do
      {:ok,
       %State{
         metadata: metadata,
         values: values,
         extensions: Map.drop(state, ["#meta" | declared])
       }}
    end
  end

  defp decode_state(_state, index, _params, _vars, source, _max_depth),
    do: error(source, ["states", index], {:expected, :object})

  defp required_values(state, required, source, path) do
    case Enum.find(required, &(not Map.has_key?(state, &1))) do
      nil -> :ok
      name -> error(source, append(path, name), :missing_state_value)
    end
  end

  defp decode_declared(state, names, source, path, max_depth) do
    Enum.reduce_while(names, {:ok, %{}}, fn name, {:ok, acc} ->
      case value(Map.fetch!(state, name), source, append(path, name), 0, max_depth) do
        {:ok, decoded} -> {:cont, {:ok, Map.put(acc, name, decoded)}}
        failure -> {:halt, failure}
      end
    end)
  end

  defp loop(json, state_count, source) do
    case Map.fetch(json, "loop") do
      :error -> {:ok, nil}
      {:ok, value} when is_integer(value) and value >= 0 and value < state_count -> {:ok, value}
      {:ok, _value} -> error(source, ["loop"], :invalid_loop_index)
    end
  end

  defp value(value, _source, _path, _depth, _max_depth) when is_boolean(value) or is_binary(value), do: {:ok, value}

  defp value(nil, source, path, _depth, _max_depth), do: error(source, path, :unsupported_null)

  defp value(value, source, path, _depth, _max_depth) when is_number(value), do: error(source, path, :unsupported_number)

  defp value(values, source, path, depth, max_depth) when is_list(values) do
    with {:ok, nested_depth} <- enter(depth, max_depth, source, path) do
      decode_list(values, source, path, nested_depth, max_depth)
    end
  end

  defp value(%{"tag" => tag, "value" => payload} = object, source, path, depth, max_depth) when map_size(object) == 2 do
    with true <- is_binary(tag) || error(source, append(path, "tag"), :invalid_variant),
         {:ok, nested_depth} <- enter(depth, max_depth, source, path),
         {:ok, decoded} <- value(payload, source, append(path, "value"), nested_depth, max_depth) do
      {:ok, %Variant{tag: tag, value: decoded}}
    end
  end

  defp value(object, source, path, depth, max_depth) when is_map(object) do
    tagged_or_record(object, source, path, depth, max_depth)
  end

  defp tagged_or_record(object, source, path, depth, max_depth) do
    hash_keys = object |> Map.keys() |> Enum.filter(&String.starts_with?(&1, "#")) |> Enum.sort()

    case hash_keys do
      [] -> decode_record(object, source, path, depth, max_depth)
      [tag] -> decode_tagged(tag, object, source, path, depth, max_depth)
      [tag | _rest] -> tagged_shape_error(tag, source, path)
    end
  end

  defp decode_tagged(tag, object, source, path, depth, max_depth) do
    case Map.fetch(@tag_reasons, tag) do
      :error -> error(source, append(path, tag), {:unknown_tag, tag})
      {:ok, reason} when map_size(object) != 1 -> error(source, path, reason)
      {:ok, _reason} -> decode_known_tag(tag, Map.fetch!(object, tag), source, path, depth, max_depth)
    end
  end

  defp tagged_shape_error(tag, source, path) do
    case Map.fetch(@tag_reasons, tag) do
      {:ok, reason} -> error(source, path, reason)
      :error -> error(source, append(path, tag), {:unknown_tag, tag})
    end
  end

  defp decode_known_tag("#bigint", payload, source, path, _depth, _max_depth) do
    if is_binary(payload) and Regex.match?(~r/^-?[0-9]+\z/, payload) do
      {integer, ""} = Integer.parse(payload)
      {:ok, integer}
    else
      error(source, append(path, "#bigint"), :invalid_bigint)
    end
  end

  defp decode_known_tag("#tup", payload, source, path, depth, max_depth) do
    decode_collection(payload, Tuple, :invalid_tuple, "#tup", source, path, depth, max_depth)
  end

  defp decode_known_tag("#set", payload, source, path, depth, max_depth) do
    decode_collection(payload, Set, :invalid_set, "#set", source, path, depth, max_depth)
  end

  defp decode_known_tag("#map", payload, source, path, depth, max_depth) when is_list(payload) do
    with {:ok, nested_depth} <- enter(depth, max_depth, source, append(path, "#map")),
         {:ok, entries} <- decode_entries(payload, source, append(path, "#map"), nested_depth, max_depth) do
      {:ok, %ITF.Map{entries: entries}}
    end
  end

  defp decode_known_tag("#map", _payload, source, path, _depth, _max_depth),
    do: error(source, append(path, "#map"), :invalid_map)

  defp decode_known_tag("#unserializable", payload, _source, _path, _depth, _max_depth) when is_binary(payload),
    do: {:ok, %Unserializable{representation: payload}}

  defp decode_known_tag("#unserializable", _payload, source, path, _depth, _max_depth),
    do: error(source, append(path, "#unserializable"), :invalid_unserializable)

  defp decode_collection(payload, module, _reason, tag, source, path, depth, max_depth) when is_list(payload) do
    with {:ok, nested_depth} <- enter(depth, max_depth, source, append(path, tag)),
         {:ok, values} <- decode_list(payload, source, append(path, tag), nested_depth, max_depth) do
      {:ok, struct!(module, values: values)}
    end
  end

  defp decode_collection(_payload, _module, reason, tag, source, path, _depth, _max_depth),
    do: error(source, append(path, tag), reason)

  defp decode_entries(entries, source, path, depth, max_depth) do
    entries
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn
      {[key, value], index}, {:ok, acc} ->
        with {:ok, decoded_key} <- value(key, source, path ++ [index, 0], depth, max_depth),
             {:ok, decoded_value} <- value(value, source, path ++ [index, 1], depth, max_depth) do
          {:cont, {:ok, [{decoded_key, decoded_value} | acc]}}
        else
          failure -> {:halt, failure}
        end

      {_entry, index}, _acc ->
        {:halt, error(source, append(path, index), :invalid_map_entry)}
    end)
    |> reverse_ok()
  end

  defp decode_record(object, source, path, depth, max_depth) do
    with {:ok, nested_depth} <- enter(depth, max_depth, source, path) do
      object
      |> Enum.sort_by(&elem(&1, 0))
      |> Enum.reduce_while(
        {:ok, %{}},
        &decode_record_field(&1, &2, source, path, nested_depth, max_depth)
      )
    end
  end

  defp decode_record_field({key, raw}, {:ok, acc}, source, path, depth, max_depth) do
    case value(raw, source, append(path, key), depth, max_depth) do
      {:ok, decoded} -> {:cont, {:ok, Map.put(acc, key, decoded)}}
      failure -> {:halt, failure}
    end
  end

  defp decode_list(values, source, path, depth, max_depth) do
    values
    |> Enum.with_index()
    |> Enum.reduce_while({:ok, []}, fn {raw, index}, {:ok, acc} ->
      case value(raw, source, append(path, index), depth, max_depth) do
        {:ok, decoded} -> {:cont, {:ok, [decoded | acc]}}
        failure -> {:halt, failure}
      end
    end)
    |> reverse_ok()
  end

  defp reverse_ok({:ok, reversed}), do: {:ok, Enum.reverse(reversed)}
  defp reverse_ok(failure), do: failure

  defp append(path, segment), do: path |> Enum.reverse() |> then(&Enum.reverse([segment | &1]))

  defp enter(depth, :infinity, _source, _path), do: {:ok, depth + 1}

  defp enter(depth, maximum, _source, _path) when depth + 1 <= maximum, do: {:ok, depth + 1}

  defp enter(_depth, maximum, source, path), do: error(source, path, {:max_depth_exceeded, maximum})

  defp error(source, path, reason), do: {:error, %Error{source: source, path: path, reason: reason}}
end

defmodule ITFOracleTest do
  use ExUnit.Case, async: false

  alias ITF.Map
  alias ITF.Set
  alias ITF.State
  alias ITF.Trace
  alias ITF.Tuple
  alias ITF.Unserializable
  alias ITF.Variant

  @moduletag :oracle
  @fixture Path.expand("fixtures/format-derived/shared-values.itf.json", __DIR__)
  @oracle Path.expand("oracle/itf_rs", __DIR__)

  test "Elixir and itf-rs 0.4.0 agree on the documented shared subset" do
    assert {:ok, trace} = ITF.load(@fixture)

    {output, 0} =
      System.cmd("cargo", ["run", "--quiet", "--locked", "--", @fixture],
        cd: @oracle,
        stderr_to_stdout: true,
        env: cleared_sensitive_environment()
      )

    assert Jason.decode!(output) == canonical_trace(trace)
  end

  defp canonical_trace(%Trace{} = trace) do
    %{
      "metadata" => trace.metadata,
      "params" => trace.params,
      "vars" => trace.vars,
      "states" => Enum.map(trace.states, &canonical_state/1),
      "loop_index" => trace.loop_index
    }
  end

  defp canonical_state(%State{} = state) do
    %{"metadata" => state.metadata, "values" => canonical_value(state.values)}
  end

  defp canonical_value(value) when is_boolean(value) or is_binary(value), do: value
  defp canonical_value(value) when is_integer(value), do: %{"#bigint" => Integer.to_string(value)}
  defp canonical_value(values) when is_list(values), do: Enum.map(values, &canonical_value/1)

  defp canonical_value(%Tuple{values: values}), do: %{"#tup" => Enum.map(values, &canonical_value/1)}

  defp canonical_value(%Set{values: values}) do
    %{"#set" => values |> Enum.map(&canonical_value/1) |> Enum.sort_by(&Jason.encode!/1)}
  end

  defp canonical_value(%Map{entries: entries}) do
    entries =
      entries
      |> Enum.map(fn {key, value} -> [canonical_value(key), canonical_value(value)] end)
      |> Enum.sort_by(&Jason.encode!/1)

    %{"#map" => entries}
  end

  defp canonical_value(%Unserializable{representation: representation}), do: %{"#unserializable" => representation}

  defp canonical_value(%Variant{}), do: raise("variants are outside the shared oracle subset")

  defp canonical_value(record) when is_map(record) do
    Elixir.Map.new(record, fn {key, value} -> {key, canonical_value(value)} end)
  end

  defp cleared_sensitive_environment do
    System.get_env()
    |> Elixir.Map.keys()
    |> Enum.filter(&Regex.match?(~r/(TOKEN|SECRET|PASSWORD|CREDENTIAL|PRIVATE_KEY|ACCESS_KEY)/i, &1))
    |> Elixir.Map.new(&{&1, nil})
  end
end

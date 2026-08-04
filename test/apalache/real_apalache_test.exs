defmodule ITF.RealApalacheTest do
  use ExUnit.Case, async: false

  alias ITF.State
  alias ITF.Trace

  @moduletag :apalache
  @fixtures Path.expand("../fixtures/apalache-0.58.3", __DIR__)

  test "Apalache 0.58.3 generates a trace accepted by the released decoder" do
    trace_path = generate_trace("Counter", 3, 12)
    assert {:ok, %Trace{vars: ["count"]}} = ITF.load(trace_path)
  end

  test "Apalache 0.58.3 repeats parameters in every generated state" do
    trace_path = generate_trace("Parameterized", 1, 0)

    assert {:ok,
            %Trace{
              params: ["N"],
              vars: ["count"],
              states: [
                %State{values: %{"N" => parameter, "count" => initial}},
                %State{values: %{"N" => parameter, "count" => next}}
              ]
            }} = ITF.load(trace_path)

    assert parameter == 2
    assert {initial, next} == {0, 1}
  end

  defp generate_trace(name, length, expected_status) do
    executable =
      System.find_executable("apalache-mc") ||
        flunk("Apalache 0.58.3 must be installed on PATH for @tag :apalache tests")

    assert {"0.58.3\n", 0} =
             System.cmd(executable, ["version"], env: cleared_sensitive_environment())

    output_root =
      Path.join(
        System.tmp_dir!(),
        "itf-real-apalache-#{System.system_time(:nanosecond)}-#{System.unique_integer([:positive])}"
      )

    File.mkdir!(output_root)

    {_output, status} =
      System.cmd(
        executable,
        [
          "--out-dir=#{output_root}",
          "simulate",
          "--config=#{Path.join(@fixtures, "#{name}.cfg")}",
          "--length=#{length}",
          "--max-run=1",
          "--output-traces",
          Path.join(@fixtures, "#{name}.tla")
        ],
        stderr_to_stdout: true,
        env: cleared_sensitive_environment()
      )

    assert status == expected_status

    trace_paths =
      output_root
      |> Path.join("**/example[0-9]*.itf.json")
      |> Path.wildcard()

    assert [trace_path] = trace_paths
    trace_path
  end

  defp cleared_sensitive_environment do
    System.get_env()
    |> Map.keys()
    |> Enum.filter(&Regex.match?(~r/(TOKEN|SECRET|PASSWORD|CREDENTIAL|PRIVATE_KEY|ACCESS_KEY)/i, &1))
    |> Map.new(&{&1, nil})
  end
end

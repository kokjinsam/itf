defmodule ITF.RealApalacheTest do
  use ExUnit.Case, async: false

  alias Apalachex.Plan
  alias Apalachex.Result
  alias Apalachex.Spec
  alias ITF.State
  alias ITF.Trace

  @moduletag :apalache
  @fixtures Path.expand("../fixtures/apalache-0.58.3", __DIR__)
  @provider_output Path.join(@fixtures, "_apalache-out")

  test "Apalache 0.58.3 generates a trace accepted by the released decoder" do
    assert %Trace{vars: ["count"]} = generate_apalachex_trace("Counter", 3, 12)
  end

  test "Apalache 0.58.3 repeats parameters in every generated state" do
    trace = generate_apalachex_trace("Parameterized", 1, 0)

    assert %Trace{
             params: ["N"],
             vars: ["count"],
             states: [
               %State{values: %{"N" => parameter, "count" => initial}},
               %State{values: %{"N" => parameter, "count" => next}}
             ]
           } = trace

    assert parameter == 2
    assert {initial, next} == {0, 1}
  end

  test "logical trace comparison ignores only the top-level description" do
    original = decode_trace!("first", "counter", 0)
    description_only = decode_trace!("second", "counter", 0)
    top_metadata_changed = decode_trace!("first", "parameterized", 0)
    state_metadata_changed = decode_trace!("first", "counter", 1)

    assert [^original, ^top_metadata_changed, ^state_metadata_changed] =
             Enum.uniq_by(
               [original, description_only, top_metadata_changed, state_metadata_changed],
               &trace_identity/1
             )
  end

  defp generate_apalachex_trace(name, length, expected_status) do
    staging_name =
      "itf-real-apalache-#{System.system_time(:nanosecond)}-#{System.unique_integer([:positive])}"

    staging_parent = Path.join(System.tmp_dir!(), staging_name)

    refute File.exists?(staging_parent)
    File.mkdir!(staging_parent)
    "../../.tool-versions" |> Path.expand(__DIR__) |> File.cp!(Path.join(staging_parent, ".tool-versions"))

    source = Path.join(staging_parent, "#{name}.tla")
    config = Path.join(staging_parent, "#{name}.cfg")

    @fixtures |> Path.join("#{name}.tla") |> File.cp!(source)
    @fixtures |> Path.join("#{name}.cfg") |> File.cp!(config)

    run_directory = Path.join(staging_parent, "run")
    refute File.exists?(run_directory)

    assert {:ok, %Spec{} = spec} =
             Spec.new(
               source: source,
               config: config
             )

    plan =
      Plan.new(spec,
        mode: :simulate,
        length: length,
        max_run: 1,
        run_directory: run_directory
      )

    assert {:ok, %Result{exit_status: ^expected_status, itf_paths: itf_paths}} =
             Apalachex.run(plan)

    refute File.exists?(@provider_output)
    assert itf_paths != []

    traces =
      Enum.map(itf_paths, fn path ->
        assert {:ok, trace} = ITF.load(path)
        trace
      end)

    assert [trace] = Enum.uniq_by(traces, &trace_identity/1)
    trace
  end

  defp decode_trace!(description, source, state_index) do
    json =
      Jason.encode!(%{
        "#meta" => %{"description" => description, "format" => "ITF", "source" => source},
        "vars" => ["count"],
        "states" => [%{"#meta" => %{"index" => state_index}, "count" => true}]
      })

    assert {:ok, %Trace{} = trace} = ITF.decode(json)
    trace
  end

  defp trace_identity(%Trace{} = trace), do: %{trace | metadata: Map.delete(trace.metadata, "description")}
end

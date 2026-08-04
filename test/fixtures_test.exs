defmodule ITFFixturesTest do
  use ExUnit.Case, async: true

  alias ITF.State
  alias ITF.Trace

  @fixtures Path.expand("fixtures", __DIR__)

  test "decodes the committed Apalache 0.58.3 fixture without Apalache installed" do
    path = Path.join(@fixtures, "apalache-0.58.3/counter.itf.json")

    assert {:ok,
            %Trace{
              metadata: %{"format" => "ITF", "varTypes" => %{"count" => "Int"}},
              vars: ["count"],
              states: [
                %State{values: %{"count" => 0}},
                %State{values: %{"count" => 1}},
                %State{values: %{"count" => 2}}
              ]
            }} = ITF.load(path)
  end

  test "decodes separately identified ADR-derived forms" do
    for fixture <- ["format-derived/shared-values.itf.json", "format-derived/variant.itf.json"] do
      path = Path.join(@fixtures, fixture)
      assert {:ok, %Trace{}} = ITF.load(path)
    end
  end

  test "decodes real Apalache containers without semantic loss" do
    path = Path.join(@fixtures, "apalache-0.58.3/rich-values.itf.json")

    assert {:ok, %Trace{states: [%State{values: values}, %State{}]}} = ITF.load(path)
    assert values["big"] == 123_456_789_012_345_678_901_234_567_890
    assert %ITF.Tuple{values: [3, "three"]} = values["tuple"]
    assert %ITF.Set{values: [4, 5]} = values["setValue"]
    assert %ITF.Map{entries: [{6, "six"}, {7, "seven"}]} = values["mapValue"]
    assert values["record"] == %{"a" => 8, "b" => "eight"}
    assert values["nested"] == [%ITF.Set{values: [10, 9]}]
  end

  test "decodes real Apalache parameters repeated in every state" do
    path = Path.join(@fixtures, "apalache-0.58.3/parameterized.itf.json")

    assert {:ok,
            %Trace{
              params: ["N"],
              vars: ["count"],
              states: [
                %State{values: %{"N" => parameter, "count" => initial}},
                %State{values: %{"N" => parameter, "count" => next}}
              ]
            }} = ITF.load(path)

    assert parameter == 2
    assert {initial, next} == {0, 1}
  end
end

defmodule ITFTest do
  use ExUnit.Case, async: true

  alias ITF.Error
  alias ITF.Map
  alias ITF.Set
  alias ITF.State
  alias ITF.Trace
  alias ITF.Tuple
  alias ITF.Unserializable
  alias ITF.Variant

  test "decodes the complete public value model and preserves raw fields" do
    json = ~S({
      "#meta":{"format":"ITF","number":1,"null":null},
      "params":["p"], "vars":["v"], "loop":0, "extra":3,
      "states":[{
        "#meta":{"index":0}, "p":true,
        "v":{"record":{"#tup":["x",{"#bigint":"-123"}]},"set":{"#set":[false,"u"]},"map":{"#map":[["k",{"#unserializable":"opaque"}]]},"variant":{"tag":"Some","value":{"#bigint":"9"}}},
        "action":"Initial"
      }]
    })

    assert {:ok,
            %Trace{
              metadata: %{"format" => "ITF", "number" => 1, "null" => nil},
              params: ["p"],
              vars: ["v"],
              loop_index: 0,
              extensions: %{"extra" => 3},
              states: [
                %State{
                  metadata: %{"index" => 0},
                  values: %{
                    "p" => true,
                    "v" => %{
                      "record" => %Tuple{values: ["x", -123]},
                      "set" => %Set{values: [false, "u"]},
                      "map" => %Map{entries: [{"k", %Unserializable{representation: "opaque"}}]},
                      "variant" => %Variant{tag: "Some", value: 9}
                    }
                  },
                  extensions: %{"action" => "Initial"}
                }
              ]
            }} = ITF.decode(json)
  end

  test "uses defaults and permits arbitrary JSON string names" do
    assert {:ok, %Trace{metadata: %{}, params: [], loop_index: nil, extensions: %{}}} =
             ITF.decode(~S({"vars":["not a TLA+ id!"],"states":[{"not a TLA+ id!":[]}]}))
  end

  test "only an exact tag/value object is variant-shaped" do
    assert {:ok, %Trace{states: [%State{values: %{"x" => record}}]}} =
             ITF.decode(~S({"vars":["x"],"states":[{"x":{"tag":true,"value":false,"other":"raw"}}]}))

    assert record == %{"tag" => true, "value" => false, "other" => "raw"}

    assert_error(
      ~S({"vars":["x"],"states":[{"x":{"tag":1,"value":true}}]}),
      ["states", 0, "x", "tag"],
      :invalid_variant
    )
  end

  test "enforces semantic depth and does not count map transport arrays" do
    json = ~S({"vars":["x"],"states":[{"x":{"#map":[["k",{"#tup":[true]}]]}}]})
    assert {:ok, _trace} = ITF.decode(json, max_depth: 2)

    assert_error(json, ["states", 0, "x", "#map", 0, 1, "#tup"], {:max_depth_exceeded, 1}, max_depth: 1)
  end

  test "validates options and arguments" do
    for fun <- [&ITF.decode/2, &ITF.load/2] do
      assert_raise ArgumentError, fn -> fun.(123, []) end
      assert_raise ArgumentError, fn -> fun.("x", %{}) end
      assert_raise ArgumentError, fn -> fun.("x", unknown: 1) end
      assert_raise ArgumentError, fn -> fun.("x", max_depth: 1, max_depth: 2) end
      assert_raise ArgumentError, fn -> fun.("x", max_bytes: 0) end
      assert_raise ArgumentError, fn -> fun.("x", max_depth: :nope) end
    end
  end

  test "max_bytes rejects only inputs larger than the limit" do
    json = ~S({"vars":["x"],"states":[{"x":true}]})
    assert {:ok, _trace} = ITF.decode(json, max_bytes: byte_size(json))
    assert_error(json, [], {:input_too_large, byte_size(json) - 1}, max_bytes: byte_size(json) - 1)
  end

  test "validates trace declarations and loop" do
    cases = [
      {~S([]), [], {:expected, :object}},
      {~S({"states":[{}]}), ["vars"], :missing_field},
      {~S({"vars":[]}), ["states"], :missing_field},
      {~S({"vars":[],"states":[]}), ["states"], {:expected, :array}},
      {~S({"vars":[1],"states":[{}]}), ["vars", 0], :invalid_name},
      {~S({"vars":["x","x"],"states":[{}]}), ["vars", 1], :duplicate_name},
      {~S({"params":["x"],"vars":["x"],"states":[{"x":true}]}), ["vars", 0], :overlapping_declaration},
      {~S({"vars":["x"],"states":[{}]}), ["states", 0, "x"], :missing_state_value},
      {~S({"params":["p"],"vars":[],"states":[{}]}), ["states", 0, "p"], :missing_state_value},
      {~S({"vars":[],"states":[{}],"loop":-1}), ["loop"], :invalid_loop_index},
      {~S({"vars":[],"states":[{}],"loop":1}), ["loop"], :invalid_loop_index}
    ]

    Enum.each(cases, fn {json, path, reason} -> assert_error(json, path, reason) end)
  end

  test "validates metadata and expression failures with exact paths" do
    cases = [
      {~S({"#meta":[],"vars":[],"states":[{}]}), ["#meta"], {:expected, :object}},
      {"not json", [], :invalid_json},
      {expr("x", "1"), ["states", 0, "x"], :unsupported_number},
      {expr("x", "null"), ["states", 0, "x"], :unsupported_null},
      {expr("x", ~S({"#bigint":"+1"})), ["states", 0, "x", "#bigint"], :invalid_bigint},
      {expr("x", ~S({"#tup":{}})), ["states", 0, "x", "#tup"], :invalid_tuple},
      {expr("x", ~S({"#set":{}})), ["states", 0, "x", "#set"], :invalid_set},
      {expr("x", ~S({"#map":{}})), ["states", 0, "x", "#map"], :invalid_map},
      {expr("x", ~S({"#map":[[true]]})), ["states", 0, "x", "#map", 0], :invalid_map_entry},
      {expr("x", ~S({"#unserializable":1})), ["states", 0, "x", "#unserializable"], :invalid_unserializable},
      {expr("x", ~S({"#wat":true})), ["states", 0, "x", "#wat"], {:unknown_tag, "#wat"}},
      {expr("x", ~S({"#set":[],"extra":1})), ["states", 0, "x"], :invalid_set}
    ]

    Enum.each(cases, fn {json, path, reason} -> assert_error(json, path, reason) end)
  end

  test "rejects a bigint with a trailing newline without raising" do
    assert_error(
      ~S({"vars":["x"],"states":[{"x":{"#bigint":"1\n"}}]}),
      ["states", 0, "x", "#bigint"],
      :invalid_bigint
    )
  end

  test "load follows regular-file symlinks, keeps source spelling, and reports file failures" do
    root = Path.join(System.tmp_dir!(), "itf-load-#{System.unique_integer([:positive])}")
    File.mkdir_p!(root)
    path = Path.join(root, "trace.json")
    link = Path.join(root, "trace-link.json")

    on_exit(fn ->
      File.rm(link)
      File.rm(path)
      File.rmdir(root)
    end)

    json = ~S({"vars":["x"],"states":[{"x":true}]})
    File.write!(path, json)
    File.ln_s!(path, link)

    assert {:ok, _trace} = ITF.load(link, max_bytes: byte_size(json))

    assert {:error, %Error{source: ^link, path: [], reason: {:input_too_large, 1}}} =
             ITF.load(link, max_bytes: 1)

    assert {:error, %Error{source: ^root, reason: :not_regular_file}} = ITF.load(root)
    missing = Path.join(root, "missing")
    assert {:error, %Error{source: ^missing, reason: {:file_error, :enoent}}} = ITF.load(missing)
  end

  defp expr(name, value), do: ~s({"vars":["#{name}"],"states":[{"#{name}":#{value}}]})

  defp assert_error(json, path, reason, options \\ []) do
    assert {:error, %Error{source: :binary, path: ^path, reason: ^reason}} = ITF.decode(json, options)
  end
end

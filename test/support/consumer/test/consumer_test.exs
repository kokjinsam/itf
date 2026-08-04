defmodule ITFConsumerTest do
  use ExUnit.Case

  test "decodes through the unpacked production package" do
    assert {:ok, %ITF.Trace{vars: ["x"]}} =
             ITF.decode(~S({"vars":["x"],"states":[{"x":{"#bigint":"1"}}]}))
  end
end

defmodule ITFConsumer.MixProject do
  use Mix.Project

  def project do
    [app: :itf_consumer, version: "0.0.0", elixir: "~> 1.18", deps: deps()]
  end

  def application, do: []

  defp deps do
    [{:itf, path: System.fetch_env!("ITF_PACKAGE_PATH")}]
  end
end

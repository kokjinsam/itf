defmodule ITF.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/kokjinsam/itf"

  def project do
    [
      app: :itf,
      version: @version,
      elixir: "~> 1.18",
      description: "An Elixir library for decoding and inspecting Apalache ITF traces.",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      package: package(),
      docs: docs(),
      source_url: @source_url,
      homepage_url: @source_url,
      test_ignore_filters: [&String.starts_with?(&1, "test/support/consumer/")]
    ]
  end

  def application, do: []

  def cli, do: [preferred_envs: [check: :test, dialyzer: :dev]]

  defp deps do
    [
      {:jason, "~> 1.4"},
      {:apalachex, "~> 0.1.1", only: :test, runtime: false},
      {:code_style, "~> 0.1.1", only: [:dev, :test], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.38", only: :dev, runtime: false},
      {:styler, "~> 1.11", only: [:dev, :test], runtime: false}
    ]
  end

  defp aliases do
    [
      check: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --strict",
        "dialyzer",
        "test"
      ]
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files: ~w(.formatter.exs CHANGELOG.md LICENSE README.md lib mix.exs)
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"],
      groups_for_modules: [
        "Public API": [
          ITF,
          ITF.Trace,
          ITF.State,
          ITF.Value,
          ITF.Tuple,
          ITF.Set,
          ITF.Map,
          ITF.Variant,
          ITF.Unserializable,
          ITF.Error
        ]
      ]
    ]
  end
end

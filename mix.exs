defmodule ReversiElixir.MixProject do
  use Mix.Project

  def project do
    [
      app: :reversielixir,
      version: "0.1.0",
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      name: "ReversiElixir",
      source_url: "https://github.com/yuta-yoshinaga/reversielixir",
      docs: [
        main: "readme",
        extras: ["README.md", "CONTRIBUTING.md", "CLAUDE.md", "SECURITY.md", "LICENSE"],
        assets: %{"docs/images" => "docs/images"},
        output: "_site",
        formatters: ["html"]
      ],
      test_coverage: [summary: [threshold: 80]],
      releases: [reversielixir: [include_executables_for: [:unix]]]
    ]
  end

  # The tests start the parts they need themselves, without a port.
  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {ReversiElixir.Application, []},
      env: [server: Mix.env() != :test]
    ]
  end

  defp deps do
    [
      {:bandit, "~> 1.16"},
      {:plug, "~> 1.21"},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end
end

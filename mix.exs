defmodule TeleDec.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/viragecloud/tele_dec"

  def project do
    [
      app: :tele_dec,
      version: @version,
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: description(),
      package: package(),
      source_url: @source_url,
      homepage_url: @source_url,
      docs: docs()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:telemetry, "~> 1.3"},

      # Development tools
      {:benchee, "~> 1.5", only: :dev},
      {:ex_doc, "~> 0.39", only: :dev, runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:styler, "~> 1.9", only: [:dev, :test], runtime: false}
    ]
  end

  defp description do
    """
    Zero-dependency Elixir library for declarative telemetry instrumentation using compile-time decorators.
    Provides clean, efficient function instrumentation with automatic event name inference and multiple optimization modes.
    """
  end

  defp package do
    [
      organization: "virage",
      licenses: ["MIT"],
      links: %{
        "GitHub" => @source_url
      },
      files: ~w(lib .formatter.exs mix.exs README.md LICENSE CHANGELOG.md)
    ]
  end

  defp docs do
    [
      main: "TeleDec",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: ["README.md", "CHANGELOG.md"]
    ]
  end
end

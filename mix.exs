defmodule Estuary.MixProject do
  use Mix.Project

  def project do
    [
      app: :estuary,
      version: "0.2.5",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),
      releases: releases(),
      dialyzer: [plt_local_path: "priv/plts", plt_core_path: "priv/plts"],
      license: ["Apache-2.0"]
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger],
      mod: {Estuary.Application, []}
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:amqp, "~> 4.3"},
      {:b58, "~> 1.0"},
      {:ex_aws, "~> 2.6"},
      {:ex_aws_sqs, "~> 3.5"},
      {:hackney, "~> 1.17"},
      {:jason, "~> 1.4"},
      {:saxy, "~> 1.7"},
      {:validate, "~> 1.3"},
      {:websockex, "~> 0.5"},
      {:yaml_elixir, "~> 2.13"},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  defp aliases do
    [test: "test --no-start"]
  end

  defp releases do
    [
      estuary: [
        include_erts: true,
        include_executables_for: [:unix],
        steps: [:assemble, :tar]
      ]
    ]
  end
end

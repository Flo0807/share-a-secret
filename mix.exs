defmodule UnfoldOnce.MixProject do
  use Mix.Project

  def project do
    [
      app: :unfold_once,
      version: "0.10.0",
      elixir: "~> 1.16",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      gettext: [write_reference_line_numbers: false],
      listeners: [Phoenix.CodeReloader]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {UnfoldOnce.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      # Core
      {:phoenix, "== 1.8.19"},
      {:phoenix_html, "== 4.4.0"},
      {:phoenix_live_view, "== 1.2.18"},
      {:bandit, "== 1.16.0"},

      # Database and Persistence
      {:ecto_sql, "== 3.15.0"},
      {:phoenix_ecto, "== 4.7.1"},
      {:postgrex, "== 0.23.1"},

      # Monitoring and Telemetry
      {:phoenix_live_dashboard, "== 0.9.1"},
      {:telemetry_metrics, "== 1.2.0"},
      {:telemetry_poller, "== 1.3.0"},

      # UI
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},

      # Utilities
      {:gettext, "== 1.1.0"},
      {:jason, "== 1.4.5"},
      {:mdex, "== 0.16.2"},
      {:mdex_pure, "== 0.1.6"},

      # Dev and Test
      {:esbuild, "== 0.10.1", runtime: Mix.env() == :dev},
      {:tailwind, "== 0.5.3", runtime: Mix.env() == :dev},
      {:phoenix_live_reload, "== 1.7.0", only: :dev},
      {:tailwind_formatter, "== 0.4.3", only: [:dev, :test], runtime: false},
      {:credo, "== 1.7.19", only: [:dev, :test], runtime: false},
      {:floki, "== 0.38.5", only: :test},
      {:lazy_html, "== 0.1.17", only: :test},
      {:igniter, "== 0.9.0", only: [:dev, :test]},
      {:tidewave, "== 0.9.3", only: [:dev]},
      {:phoenix_test, "== 0.14.0", only: :test, runtime: false},
      {:phoenix_test_playwright, "== 0.19.0", only: :test, runtime: false},
      {:a11y_audit, "== 0.6.0", only: :test}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"],
      "assets.setup": ["cmd npm ci --prefix assets", "esbuild.install --if-missing"],
      "assets.build": ["tailwind default", "esbuild default"],
      "assets.deploy": ["tailwind default --minify", "esbuild default --minify", "phx.digest"],
      precommit: [
        "compile --warnings-as-errors",
        "deps.unlock --unused",
        "format",
        "cmd npm run typecheck --prefix assets",
        "cmd npm run lint --prefix assets",
        "cmd npm test --prefix assets",
        "test"
      ]
    ]
  end
end

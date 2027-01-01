defmodule PhoenixKitComments.MixProject do
  use Mix.Project

  @version "0.12.0"
  @source_url "https://github.com/BeamLabEU/phoenix_kit_comments"

  def project do
    [
      app: :phoenix_kit_comments,
      version: @version,
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases(),

      # Hex
      description:
        "Comments module for PhoenixKit — polymorphic threading, likes/dislikes, and moderation",
      package: package(),

      # Dialyzer
      dialyzer: [
        plt_add_apps: [:phoenix_kit],
        ignore_warnings: ".dialyzer_ignore.exs",
        list_unused_filters: true
      ],

      # Docs
      name: "PhoenixKitComments",
      source_url: @source_url,
      docs: docs()
    ]
  end

  def application do
    [
      extra_applications: [:logger, :phoenix_kit]
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp aliases do
    [
      quality: ["format", "credo --strict", "dialyzer"],
      "quality.ci": ["format --check-formatted", "credo --strict", "dialyzer"],
      precommit: [
        "compile --force --warnings-as-errors",
        "deps.unlock --check-unused",
        # Scan for retired Hex deps. Run via `cmd` so Hex bootstraps in a fresh
        # process — the hex.* archive tasks aren't resolvable via Mix.Task.run
        # inside an alias.
        "cmd mix hex.audit",
        "quality.ci"
      ]
    ]
  end

  # phoenix_kit resolves from Hex by default. For cross-repo work against a
  # local checkout, export PHOENIX_KIT_PATH=../phoenix_kit. Unset => the
  # published pin, so mix hex.publish / CI are unaffected.
  defp pk_dep(app, requirement, opts \\ []) do
    env_var = String.upcase(Atom.to_string(app)) <> "_PATH"

    case System.get_env(env_var) do
      nil when opts == [] -> {app, requirement}
      nil -> {app, requirement, opts}
      path -> {app, [path: path, override: true] ++ opts}
    end
  end

  defp deps do
    [
      # PhoenixKit provides the Module behaviour and Settings API.
      # Floor 3.15.0, the core this module is built and tested against.
      # It requires Leaf 0.18.3, so every Leaf this module meets has
      # `notify`, `style_nonce` and `Leaf.Markdown.to_html/2`, which comments
      # are drawn with. New in it: `PhoenixKit.Migrations.ModuleChain` (the
      # migration version reader), `Mentions.Live.answer/2` with `people:`,
      # `<.time_ago live>` and the plain `<.stat_card>`. It also carries
      # `PhoenixKitWeb.CSP` (3.10: the page's nonces, the live-session
      # hooks), `Mentions.forget_source/2`, `UserInfo.person_chip/1`, the
      # acting session's `Scope.acting_user_uuid/1` and
      # `PhoenixKitWeb.Actor.opts/1`, and
      # everything the first 3.x floor (3.5.0) was for: the `AudioRecorder`
      # taking the page's upload (voice notes), the `file_references/0` and
      # `expected_schema/0` callbacks, `Storage.ResourceFolders`,
      # `PhoenixKitWeb.Actor`, `PhoenixKit.Activity.log/3` and V166's
      # attribution columns.
      # Patch-precise floor in the compound form, so the ceiling stays open
      # through every core 3.x (see test/core_pin_conformance_test.exs).
      pk_dep(:phoenix_kit, ">= 3.15.0 and < 4.0.0"),

      # LiveView is needed for the admin pages.
      {:phoenix_live_view, "~> 1.1"},

      # Phoenix.LiveViewTest parses rendered HTML with this from LV 1.1 on;
      # without it `element/2` and `has_element?/2` raise.
      {:lazy_html, "~> 0.1", only: :test},

      # Giphy API client used by the optional Giphy picker in the comment form.
      {:giphy_api, "~> 0.1.1"},

      # NOTE: markdown rendering uses MDEx (lib/.../web/markdown.ex calls it
      # directly), but mdex is NOT declared here — phoenix_kit core depends on
      # it and provides it transitively, so every module shares one resolved
      # version. Same arrangement as leaf. Don't re-add a direct mdex dep.

      # Optional: add ex_doc for generating documentation
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},

      # Code quality
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url},
      files:
        ~w(lib priv/gettext priv/static .formatter.exs mix.exs README.md CHANGELOG.md LICENSE)
    ]
  end

  defp docs do
    [
      main: "PhoenixKitComments",
      source_ref: "v#{@version}"
    ]
  end
end

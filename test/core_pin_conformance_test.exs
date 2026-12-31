defmodule PhoenixKitComments.CorePinConformanceTest do
  use ExUnit.Case, async: true

  @moduledoc """
  Guards the `:phoenix_kit` requirement against being re-narrowed to a single
  core MINOR, and against a local path override reaching a commit.

  The trap is the three-segment form: `~> 2.0.x` expands to
  `>= 2.0.x and < 2.1.0`, so no 2.1 or later core satisfies it. The breakage
  lands on CONSUMERS, never here — a host depending on both this module and a
  newer core minor gets an unsolvable dependency set and `mix deps.get` fails
  outright, with no degraded mode. Nothing else in this repo's own test run
  would notice, which is why the check is a test rather than a convention.

  The requirement is `>= 3.15.0 and < 4.0.0`. The floor is the core
  this module is built and tested against. It
  requires Leaf 0.18.3, so every Leaf this module meets has `notify`,
  `style_nonce` and `Leaf.Markdown.to_html/2` (comments are drawn with it). It
  carries `PhoenixKit.Migrations.ModuleChain`, `Mentions.Live.answer/2` and
  `<.time_ago live locale>` (3.15), `PhoenixKitWeb.CSP` (3.10), `Mentions.forget_source/2`,
  `UserInfo.person_chip/1`, the acting session's `Scope.acting_user_uuid/1`
  and `PhoenixKitWeb.Actor.opts/1`, and what the earlier 3.5.0 floor was for: the
  `AudioRecorder` taking a page's upload (`upload=`, `start_button=`,
  `start/2`), which the composer's voice notes are built on, the
  `file_references/0` and `expected_schema/0` callbacks, `Storage.ResourceFolders`,
  `PhoenixKitWeb.Actor`, `Activity.log/3` and V166's attribution columns.
  The ceiling is open through every core 3.x.
  """

  @must_admit ["3.15.0", "3.15.1", "3.16.0", "3.99.9"]
  @must_reject [
    "1.7.236",
    "2.0.0",
    "2.65.0",
    "2.99.4",
    "3.0.0",
    "3.5.0",
    "3.10.0",
    "3.10.9",
    "3.11.0",
    "3.11.9",
    "3.12.0",
    "3.12.9",
    "3.13.0",
    "3.13.9",
    "3.14.0",
    "3.14.1",
    "3.14.9",
    "4.0.0"
  ]

  test "the :phoenix_kit requirement admits every core >= 3.15.0 minor and nothing else" do
    requirement = core_requirement()

    assert match?({:ok, _parsed}, Version.parse_requirement(requirement)),
           "`:phoenix_kit` requirement #{inspect(requirement)} is not a valid requirement"

    for version <- @must_admit do
      assert Version.match?(version, requirement),
             "`:phoenix_kit` requirement #{inspect(requirement)} rejects core #{version}. " <>
               "A pin that excludes a core minor breaks `mix deps.get` for every host " <>
               "running this module alongside that core. Keep the floor patch-precise " <>
               "and the ceiling open (`>= 3.15.0 and < 4.0.0`), never a three-segment `~>`."
    end

    for version <- @must_reject do
      refute Version.match?(version, requirement),
             "`:phoenix_kit` requirement #{inspect(requirement)} admits core #{version}, " <>
               "which is outside the range this module is verified against."
    end
  end

  # Resolution order matters. `Mix.Project.config()` is exact, but it reports the
  # dep as it resolved THIS run — and `pk_dep/3` rewrites it to a `path:` tuple
  # whenever PHOENIX_KIT_PATH is exported, which is the workspace's sanctioned way
  # to run this suite against unreleased core. Reading the committed literal from
  # mix.exs as a fallback keeps the check meaningful under that override instead
  # of failing the documented workflow — and it still fails when a path dep is
  # COMMITTED, because then there is no literal left to find.
  defp core_requirement do
    resolved_requirement() || committed_requirement() ||
      flunk("""
      No version requirement found for `:phoenix_kit`.

      Neither the resolved dep nor mix.exs carries one, which means a `path:`
      dep has been committed. That ships a broken package and breaks every
      other consumer's build — restore the published requirement.
      """)
  end

  defp resolved_requirement do
    Mix.Project.config()
    |> Keyword.get(:deps, [])
    |> Enum.find_value(fn
      {:phoenix_kit, requirement} when is_binary(requirement) -> requirement
      {:phoenix_kit, requirement, _opts} when is_binary(requirement) -> requirement
      _ -> nil
    end)
  end

  # First match wins, matching how every other tool in the workspace reads this
  # pin. Covers both the bare `{:phoenix_kit, "..."}` and the `pk_dep(:phoenix_kit,
  # "...")` forms, since the captured text is identical in each.
  defp committed_requirement do
    case Regex.run(~r/:phoenix_kit,\s*"([^"]+)"/, File.read!("mix.exs")) do
      [_full, requirement] -> requirement
      _ -> nil
    end
  end
end

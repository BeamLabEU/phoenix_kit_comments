# PR #63 — Read the migration version through core's ModuleChain

**Reviewer:** Claude
**Author:** Max Don (mdon)
**Reviewed:** 2026-12-31, head `bfd6658`, based on `main` `b1dac14` (the PR is open)
**Verdict:** the change is right; **do not merge yet**. It needs a core release that carries
`PhoenixKit.Migrations.ModuleChain` (core PR #1162, merged to core's `main`, not in 3.14.1, the
newest release on Hex).

Nothing was changed on the PR's branch or merged. The findings below are for the merge.

## Findings

### Blocker: on the released core the module's migrations do not work
The PR says so itself; this is what it looks like. With the Hex pin (3.14.1) every function of
`Migrations` that touches the prefix or the version raises `UndefinedFunctionError`, so a host's
update could not run this chain. The suite ends with 179 tests, 12 failures, **511 excluded**:
`test_helper.exs` reads the version too, rescues the error and reports the database as "not usable".

At the merge, in the same change, raise the floor to the core release that has `ModuleChain`:
`mix.exs` (requirement and comment), `mix.lock`, `test/core_pin_conformance_test.exs`
(`@must_admit` and texts), `README.md`, and "Depends on" and the pin rule in `AGENTS.md`.

### IMPROVEMENT - MEDIUM: the behaviour the PR is for has no test
The one intended change is that a version that cannot be read raises instead of reading 0. All ten
tests in `migrations_version_test.exs` pass against the old reader as well, so a return to
`rescue _ -> 0` would go unnoticed. The test at the end of this file covers it: with the PR it
passes, with the reader on `main` both cases fail ("nothing was raised").

### IMPROVEMENT - MEDIUM: `needs_unreleased_core` should not be merged
The tag keeps the new tests out of the default run until core is released, but the PR cannot be
merged before that, and without that core the rest of the suite fails anyway (above). Merged as it
is, the tests that guard the version reader would be skipped in every normal run until somebody
remembers the tag. Drop the `@moduletag` and the `test_helper.exs` change when the floor is raised.

### NITPICK: texts that still describe the old code
- The moduledoc and the `up_statements/2` doc say `DO $$`; the guard is `DO $pk_guard$` now.
- With the floor raised, the tests' `~r/DO \$(?:pk_guard)?\$/` can be `~r/DO \$pk_guard\$/`.
- "Database & migrations" in `AGENTS.md` should say that the reader, the prefix check and the
  constraint guard are core's `ModuleChain`, and that an unreadable version raises.

### NITPICK: the stated risk is smaller here than in other modules
The description and the commit message say that a false 0 leads to a migration whose rollback drops
the tables. This chain's `down/1` never drops a table; here a false 0 means a needless wrapper
migration, whose rollback clears the marker. Raising is still the right answer.

## Checked, no finding

- **Installed sites read the same version.** Same marker prefix, same table, an unmarked table still
  reads 0. A partitioned table is now found too; this one is not partitioned.
- **Core handles the raise.** `PhoenixKit.Migrations.Modules` reports the module as `:error` and
  `pending/1` leaves it out, so no migration is written; `Repair` answers `:unknown`.
- **The shipped statements are the same SQL** apart from the dollar-quote tag, so "never edit a
  shipped version's statements" holds. `ExpectedSchema` describes the catalog, not the statement
  text, and needs no regeneration.
- **The prefix rule** is core's own, which core's install applies already. It adds a length limit.
  An argument that is neither a list nor a map, or a `:prefix` that is not a string, no longer
  reads as `public` without a word.
- **No other caller** in this package relied on the old 0; only `test_helper.exs` reads the version.

## Verification

- Against core `main` (`bac482e70`, `PHOENIX_KIT_PATH`), `--include needs_unreleased_core`:
  691 tests, 0 failures.
- The steps of `mix precommit` against the same core (forced compile with warnings as errors, unused
  deps, `hex.audit`, format, `credo --strict`, dialyzer): all pass.
- Against Hex core 3.14.1: 179 tests, 12 failures, 511 excluded.

## The missing test

`test/phoenix_kit_comments/migrations_unreadable_test.exs`; needs no database.

```elixir
defmodule PhoenixKitComments.MigrationsUnreadableTest do
  @moduledoc """
  A version that cannot be read raises. It never reads as 0: 0 means "not
  installed", and `mix phoenix_kit.update` answers it with a new migration.
  """
  use ExUnit.Case, async: false

  alias PhoenixKit.Migrations.ModuleChain.UnreadableError
  alias PhoenixKitComments.Migrations

  defmodule ErrorRepo do
    def query(_sql, _params, _opts \\ []),
      do: {:error, %DBConnection.ConnectionError{message: "down"}}
  end

  defmodule DeadPoolRepo do
    def query(_sql, _params, _opts \\ []), do: exit({:noproc, :dead_pool})
  end

  setup do
    repo = Application.get_env(:phoenix_kit, :repo)
    on_exit(fn -> Application.put_env(:phoenix_kit, :repo, repo) end)
  end

  for repo <- [ErrorRepo, DeadPoolRepo] do
    test "#{inspect(repo)}: raises instead of answering 0" do
      Application.put_env(:phoenix_kit, :repo, unquote(repo))
      assert_raise UnreadableError, fn -> Migrations.migrated_version_runtime() end
    end
  end
end
```

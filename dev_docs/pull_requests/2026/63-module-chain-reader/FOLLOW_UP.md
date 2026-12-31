# PR #63 — follow-up

The PR was closed and folded into #64, which was merged on 2026-12-31 on core 3.15.0, the release
that carries `ModuleChain`. Every finding of `CLAUDE_REVIEW.md` is resolved in that merge:

- **Blocker:** the core floor is `>= 3.15.0 and < 4.0.0`.
- **No test for the new behaviour:** added as `test/phoenix_kit_comments/migrations_unreadable_test.exs`.
- **`needs_unreleased_core`:** the tag and the `test_helper.exs` change were not merged; the version
  tests run by default.
- **Texts:** the moduledoc, `AGENTS.md` and the tests' regexes describe core's guard.

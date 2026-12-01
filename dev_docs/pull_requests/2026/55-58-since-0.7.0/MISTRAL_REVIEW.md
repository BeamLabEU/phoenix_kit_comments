# Mistral Vibe Review — everything since 0.7.0 (fix commit `0b65552`)

**Reviewer:** Mistral Vibe
**Range:** the direct fix commit `0b65552` on top of PRs #55/#56/#58 (already reviewed in their own dirs)
**Reviewed:** 2026-12-01

## Findings

### No new bugs found
- `update_comment/3`: the preload copy now skips associations the locked update itself loaded (`:media`), so a caller's stale media cannot overwrite the fresh one; associations loaded on the result stay. The widened doc matches the code (`transition_locked/2`, first-publication callback, `{:error, :not_found}`).
- `with_locked_comment/2` logs a rescued exception by `inspect(error.__struct__)` and an exit by `exit_summary/1` — never the term, which can carry the comment. Consistent with the module's logging rule.
- `mention_chip_html/5` passes the viewer's `pk_scope` into core's `person_chip/1`; with a `nil` scope (host embeds without one) the chip_assigns carry `scope: nil`, which core's component accepts (optional attr). `assigns[:pk_scope]` is always present in the component's render assigns (the `pk_scope` attr).
- `always_open_box?/2` hides Cancel only on the always-open primary box; a clicked-open box at the other `:both` position keeps it. Matches the template's `:if`.

### NITPICK — none carried into code
Nothing actionable; the changes are minimal and consistent with AGENTS.md.

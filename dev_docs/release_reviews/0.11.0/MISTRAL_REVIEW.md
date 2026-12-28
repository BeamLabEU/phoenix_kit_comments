# Release review: 0.11.0 (second reviewer)

**Reviewer:** Mistral Vibe
**Reviewed:** 2026-12-28, `v0.10.0..67e8014` plus the fixes in the commit that adds
this file. Method: own read of the full `lib/phoenix_kit_comments.ex` and
`comments_component.ex` diffs (context API, edit races, mention flow, `text_transform`,
metadata bounds, GIF gating), plus two read-only subagents — one over the four admin
files (`index.ex`, `index.html.heex`, `settings.ex`, `settings.html.heex`), one over
the test changes. Every finding below was verified against the current code, and
every fix was mutation-checked (the new test fails with the fix reverted).

The first reviewer's fixes (`keep_typed_edit/3`, `save_after_status_change/4`,
`require_status` on every edit) check out: I traced both race interleavings through
`save_edit` → `save_edit_for` → `do_update_comment` → `moderated_edit/4` →
`transition_locked/2`, including the retry terminator (a second `:status_changed`
after the re-decide closes the form). The mention flow around requeued edits is
sound: `sync_comment_mentions/2` gates on `"published"`, so an edit that goes back
to `pending` pings nobody at edit time; the approval fires `notify_published/2`,
which syncs the new mentions and — via `Comment.first_publication?/1` — does not
re-fire `on_comment_published/3`. Bulk "pending" keeps the words (no
`forget_mentions`), single and bulk hide forget them, as documented.

## Findings

### BUG - MEDIUM: the detach success path reloaded the modal and then wiped the reload in the same pipeline (fixed)

`index.ex` `detach_attachment`: `reload_viewing_comment(comment.uuid, rule)` ran
before `refresh(rule)`, and `refresh` → `load_comments` ends with
`assign(:viewing_comment, nil)` — the fresh read was dead code and the modal closed
after every successful removal, so freeing several of a comment's files meant
reopening the modal per file. The error branch kept the modal open, so success and
failure contradicted each other. Fixed: `refresh(rule, close_modal: false)` runs
first (new opt threading through `refresh/3` → `load_comments/3`, default unchanged
for every other caller), then `reload_viewing_comment/3` assigns the fresh read;
the reload now also merges `modal_context/2` back into `:resource_context` (the
refresh rebuilds it from the list alone) and closes the modal if the row vanished.
A crafted event that did not come from the modal still opens nothing — the reload
keeps its "only if that modal is open" guard. Pinned by extending
`moderation_live_test.exs` ("Remove attachment takes the file off…") with
`assert has_element?(view, ".modal.modal-open")`; fails with the old pipeline order.

Judgment call to flag: I read the dead reload plus the error branch as intent
("modal stays open, content refreshed") and fixed toward that, rather than deleting
the reload and accepting close-on-success like `moderate/4`. If close-on-success was
the design, say so and I will flip it — the test pins whichever we choose.

### BUG - MEDIUM: the settings Edit path bypassed the new link-pattern refusal (fixed)

`do_add_resource_path/2` refuses a type its module links (handler or module
template — core reads those first, so a setting pattern is never used), but
`edit_resource_path` accepts any client-supplied type and `do_save_resource_path/2`
re-checked nothing but the format. Two crafted events
(`edit_resource_path %{type: "gadget"}` → `save_resource_path`) stored a pattern
core never reads — exactly what the changelog claims is refused. Fixed: the save
re-checks `module_linked_types()` and answers with the same msgid as Add. Pinned by
"a crafted edit + save cannot store a pattern for a module-linked type" in
`settings_live_test.exs`; fails with the refusal removed.

Edge to know: a type that gained a module link *after* a template was saved (the
0.10.0 Add allowed it) can no longer be edited — the save refuses with the accurate
"a pattern here would never be used". Remove is the recourse. I chose the
unconditional refusal over a "only when no template exists" variant because the
message is true in both cases and the rule stays one line.

### IMPROVEMENT - HIGH (tests): the placeholder "files" assertion was vacuous (fixed)

`context_hardening_test.exs` "a … parent comes without its text, files or GIF"
asserted `placeholder.media == []` on a fixture that never attaches media — it
passed even if `as_placeholder/1` stopped blanking `media`, while the changelog
Security section claims a taken-down comment hands over no files. The test now
attaches a real row (`stored_file!` moved to module level, `attach_media/2`), asserts
the row exists before and after (withheld from the page, not deleted — it still
guards the file), and fails for all three statuses with the blanking reverted.

### IMPROVEMENT - MEDIUM (tests): gaps in the new coverage (fixed)

- `detach_attachment` was absent from the crafted out-of-scope-uuid suite
  (`moderation_scope_test.exs`); added with a real attachment asserted to survive
  the refusal.
- The component hide-race test exercised only the moderator branch of
  `moderated_edit/4`; added the plain-author variant, whose attrs carry
  `status: "pending"` — the refusal must stop a status write as well as a text
  write on the hidden row (`comments_component_test.exs`).
- The reply-draft test staged no files although the changelog claims files move
  with the draft; it now stages a PDF, asserts it renders in the reply box, submits,
  and asserts the reply carries the media row. Note: the render-level assertion
  alone cannot pin this — in the test env a cancelled entry keeps `cancelled?: true`
  and still renders until its channel exits — so the load-bearing assertion is the
  media row after submit (mutation-checked: `cancel_staged_files()` in the reply
  handler fails it). That submit is the first test to write through core's default
  local bucket, so the test removes what it writes under `priv/media` on exit and
  `.gitignore` now ignores the directory.

### NITPICK (tests): small pins added

- `giphy_url?/1`: lookalike hosts (`giphy.com.evil.example`, `notgiphy.com`,
  `evilgiphy.com`) and non-binary input — the cases an `ends_with?` refactor would
  break (`markdown_test.exs`).
- `update_comment/3`: `require_status` as a list, and `require_status` on a vanished
  row (`:not_found`) (`context_hardening_test.exs`).

### NITPICK: not changed, on record

- `do_add_resource_path/2`'s two refusal branches are asymmetric (only the first
  pipes through `load_settings/1`). Deliberate, now commented: the first branch's
  fresh DB read can contradict the page's stale assign (another tab added the
  template), so the page reloads; the second walks the module registry, not the DB —
  nothing to reload.
- AGENTS.md's "check their key in mount/3 and again on every event" is not literal:
  read-only events (`filter`, `close_comment`, `switch_settings_tab`,
  `edit_resource_path`, …) skip the per-event check. Benign today — no DB write, no
  data beyond what the page already rendered, mount gates both pages, and every
  write event is `authorized/2`-wrapped — but a future event added to those clauses
  inherits the gap. Worth either aligning the code or amending the invariant.
- `concurrent_detach_test.exs`'s first removal is hand-rolled SQL, not
  `detach_comment_media/3`, and `Task.yield(second, 300)` accepts both outcomes; the
  lock *is* pinned by the final assert, but a slow machine could pass it unlocked.
- `settings_live_test.exs` writes core's private `:registered_modules` key; the
  coupling pre-exists in `test_helper.exs`.
- `test_host_live.ex`'s `counted_verify/1` reports to the globally registered
  `:project_voice_test`; safe only because `LiveCase` is `async: false`.

## Verified clean (no finding)

- Floor `>= 3.14.1 and < 4.0.0` consistent across `mix.exs`, README, AGENTS.md and
  `core_pin_conformance_test.exs` (admits 3.14.1+, rejects 3.14.0 and below).
- `comments_with_text/1` now including the viewer's own pending comments feeds only
  body rendering (`render_bodies/1`), never mention delivery.
- `transition_locked/2` refusals are values, not rollbacks — a host's enclosing
  transaction stays usable (pinned by an existing test).
- `client_metadata/2` bounds (50 keys × 100 chars × value ≤ comment limit) are
  deterministic (sorted before take).
- Admin files: all gettext msgids present in the pot and all 8 locales; no inline
  event handlers; every path through `Routes.path/1`; detach authorisation re-reads
  through `get_comment_for_moderation/3` under a freshly computed rule; logging
  carries uuids/enums only.
- The tab-switch draft fix (one form around all panes, `load_settings/1` not
  re-assigning the form) is correctly implemented.

## Tests

Full suite: 648 tests, 0 failures (plus the new ones above). Gate: `mix precommit`
clean — compile `--warnings-as-errors`, `deps.unlock --check-unused`, `hex.audit`,
format check, `credo --strict`, dialyzer. Every fix above was mutation-checked: with
the fix reverted, its test fails.

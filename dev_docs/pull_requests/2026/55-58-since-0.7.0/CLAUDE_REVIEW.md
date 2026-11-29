# Claude Review — everything since 0.7.0

**Reviewer:** Claude
**Range:** `v0.7.0..4a7fac8` — PRs #55 (composer and mentions), #56 (first publication), #58 (avatar crop and attachments) and the direct commits around them (nonce CSP, Cancel label, attachment types, dependency bumps)
**Reviewed:** 2026-11-29

Each PR already has a Codex review and follow-up. This pass reads the combined diff against the 0.7.0 tag, the way it will ship.

## Findings

### BUG - LOW — the second box of `:both` could not be cancelled under `composer_start_open` (fixed)
The Cancel button was hidden whenever `composer_start_open` was on and no reply was open. With `composer_position={:both}` the always-open box is the primary one (top), but a reader can still open the bottom box by a click. That box had no Cancel either, so only the top box's "Write comment" button moved the editor back. Cancel is now hidden only on the always-open box itself (`always_open_box?/2`: the primary position, not a reply, not the other box). Test: "the box opened at the other position of :both can be cancelled" (`component_hardening_test.exs`).

### IMPROVEMENT - MEDIUM — the mention chip was built without the viewer's scope (fixed)
`mention_chip_html/4` called core's `UserInfo.person_chip/1` without `scope`. Core shows an email-derived picture (Gravatar) only to a viewer whose scope may see emails, so every viewer saw initials, including staff who see the picture in core's own `mention_text` (which passes `scope={@scope}`). The chip now gets the component's `pk_scope`. A viewer without the `users` key still gets initials. Test: "the chip takes the viewer's scope for an email-derived picture" (`mention_chips_test.exs`), covering both viewers.

### IMPROVEMENT - MEDIUM — a failed mention delivery left no trace (fixed)
`with_locked_comment/2`, which wraps `Mentions.sync/4`, `Mentions.notify/2` and `forget_source/2`, rescued every exception and exit and returned `:ok` without logging. The old component helper did the same, but the code now also runs on every approval, restore and server-side publish, so a broken core seam would silence every ping with no log line at all. It now logs `inspect(error.__struct__)` or `exit_summary/1`, following the module's logging rule: never the message, which can carry the comment.

### NITPICK — `update_comment/3` doc and preloads (fixed)
- The doc still said `delete_comment/2` passes `broadcast: false` (it no longer goes through `update_comment/3`). It did not say that the change is made on the locked stored row, that a publishing `:status` runs the first-publication callback and mention pings, or that a vanished row is `{:error, :not_found}`. All four points are now in the doc.
- The caller's loaded associations were merged over the result unconditionally. That replaced the `:media` the update had just read under the lock with the caller's possibly stale copy. Now only associations the result has not loaded are copied over.

### NOTED — the `## Unreleased` CHANGELOG section covers only the CSP fix
Per AGENTS.md the entry is written in the release commit. These are the changes since 0.7.0 that it currently omits:
- `composer_start_open`
- DOM ids built from the component id instead of the CID. This is visible to hosts and tests that targeted `comment-composer-<cid>-top`.
- Mentions ping only on publication, including the first publication after moderation.
- The `metadata["published_once"]` mark, and the widened `on_comment_published/3` semantics (restore and server-side publish).
- `update_comment/3` works on the locked row and can return `{:error, :not_found}`.
- Mention notifications are forgotten when their comment is deleted.
- Composer fixes: the composer is emptied after a post, and Cancel drops staged files.
- Wider attachment types, including MIME inference for untyped files.
- `:thumb_style` on `resolve_comment_resources/1`.
- Core's `person_chip` for mentions.
- The comment link drops the record's own fragment.
- "Cancel" replaces "Hide", and the attach menu labels are renamed.
- The fixes in this review.

### NOT CHANGED — mention delivery runs inside the comment's row lock
`Mentions.notify/2` writes activity rows that broadcast and fan out to notifications. Because it runs inside `with_locked_comment/2`'s transaction, a bell can receive the broadcast a moment before the row commits. A nested `rollback` in core's `log_unless_forgotten/2` would also roll back the whole delivery. The lock is the PR #55 fix: it serialises delivery with hide and delete, so a hidden comment's text is never quoted. Core's own `log_unless_forgotten/2` already logs inside a transaction. Moving delivery out of the lock would reopen that race, so this stays.

### Checked, no change
- The published-mark logic (`mark_publication/2`, `keep_publication_mark/1`, `first_publication?/1`) across insert, edit, metadata clear, patch and legacy rows: consistent with the follow-ups.
- `Attachments.content_type/2`: every listed extension resolves to a specific MIME type, and a specific browser type wins.
- The CSP nonce comes from core's process dictionary, restored by core's `on_mount`. A host live session needs core's `live_session`/`on_mount` halves, as core's guide says.
- `send_update` to an unmounted Leaf (reset, or post from a box that closes) is only a `Logger.debug` in LiveView.
- The recorder id is base64url-encoded, so it is safe in core's CSS selector. The other DOM ids use the raw component id, which is never put into a selector.

## Verification
`mix precommit` clean (format, warnings-as-errors, unused deps, hex.audit, credo --strict, dialyzer); `mix test`: 519 tests, 0 failures (two new).

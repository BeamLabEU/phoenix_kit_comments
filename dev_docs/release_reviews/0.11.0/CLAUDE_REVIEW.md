# Release review: 0.11.0

**Reviewer:** Claude
**Reviewed:** 2026-12-28, `v0.10.0..e090113` (11 commits, including PR #61)

Read: every change under `lib/`, `mix.exs`, the README and the earlier reviews of this
range (`pull_requests/2026/61-text-transform-and-moderation`, `reviews/2026-12-24-pre-pr-review`).
The findings marked fixed are fixed in the commit that adds this file.

## Findings

### BUG - MEDIUM: a refused edit loses the typed text in the plain text box (fixed)
`save_edit` never stored what was submitted, so after a refusal the server still rendered the
stored text, and LiveView puts that back into a field without the focus (Save has it). The new
"too long once expanded" refusal and the removed `required` make refusals more likely. The form
now renders what was typed, label included (`keep_typed_edit/3`). With Leaf the text already
came through `editing_content`.

### BUG - MEDIUM: an edit racing an approval is thrown away (fixed)
Left open in the PR #61 review. The author rewording a pending comment got "This comment is no
longer available." if a moderator approved it between the read and the write, and the text was
lost. The save is now decided once more as an edit of a published comment, so it goes back to
pending under Require Moderation (`save_after_status_change/4`). No new wording needed.

### BUG - MEDIUM: an edit that does not go back to pending could rewrite a hidden comment (fixed)
Only the re-queued edit passed `require_status`. A moderator's edit, or any edit without Require
Moderation, that raced a hide or delete changed the text of the hidden or deleted row and
answered "Comment updated". Every edit from the component now requires the status it was
decided on.

### NITPICK: README named core 3.13, and did not mention edits under moderation (fixed)

### IMPROVEMENT - MEDIUM: restoring an emptied comment publishes a blank one (not changed)
Also from the PR #61 review. `restore_comment/2` cannot simply refuse a blank comment:
`:allow_empty_content` comments (annotation anchors) are blank on purpose, and the row does not
record which kind it is.

## For the second reviewer

- Behaviour changes hosts will notice: edits go back to `pending` under Require Moderation, and
  hiding permanently removes a comment's words from mention notifications. Both head the
  changelog entry.
- `count_comments/3` still counts pending and hidden comments by default (documented).
- The new race tests use a telemetry hook on the component's own read to act between read and
  write (`between_read_and_write/1`).

## Tests

Three added in `comments_component_test.exs`; all three fail without the fixes.

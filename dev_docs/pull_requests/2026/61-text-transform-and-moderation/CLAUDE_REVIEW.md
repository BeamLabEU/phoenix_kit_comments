# PR #61 — Add a text_transform hook to the comment box; fix moderation, reactions, attachments and the admin pages

**Reviewer:** Claude
**Author:** Max Don (mdon)
**Reviewed:** 2026-12-28, head `d64ddd0`, merged locally onto `main` `e5c79d3` (the PR was open and based on core 3.13; `main` is on 3.14)

The merge is clean and the PR's 637 tests pass on core 3.14. The findings below are fixed in the commit that adds this file, unless marked otherwise.

## Findings

### BUG - MEDIUM — a refused `detach_comment_media/3` rolled back the caller's transaction (fixed)
`detach_locked/2` answered `:not_found` and `:only_content` with `repo().rollback/1`. Inside a host's own transaction that aborts the host's work, although nothing was written here. It is the defect this PR removes from `transition_locked/2` and `lock_comment/1`, reintroduced in its new function. Refusals are now values; only a failed delete rolls back.

### BUG - MEDIUM — "only content" counted a GIF no page shows (fixed)
The check took any `metadata["giphy"]["url"]` as content, while the thread, the moderation modal and the changeset now accept only an address `giphy_url?/1` allows. Removing the one attachment of a comment with any other address left the blank comment the check exists to prevent.

### NITPICK — wrong refusal for a file the comment does not carry (fixed)
The content check ran before the lookup, so a foreign or malformed file uuid on an attachment-only comment answered `:only_content` where the docs promise `:not_found`. The lookup comes first now.

### NITPICK — misplaced comment and a stale doc line (fixed)
`reload_viewing_comment/3` had been inserted between `failure_reason/1` and its comment in `web/index.ex`. AGENTS.md said only hidden and pending placeholders arrive blanked; deleted ones do too, and the GIF goes with the text.

### NITPICK — an author's edit racing an approval says the comment is gone (not changed)
If a moderator approves a pending comment between the author's read and write, `require_status: "pending"` refuses the edit, and the author sees "This comment is no longer available." on a comment that is now public; the typed edit is lost. Refusing is deliberate and the window is only the time between two queries, so better wording is left to the author.

### IMPROVEMENT - MEDIUM — restoring an emptied comment publishes a blank one (not changed)
The page tells a moderator to delete an attachment-only comment and then remove its file. `restore_comment/2` checks no content, so restoring that comment afterwards brings back an empty row (published without Require Moderation). Refusing needs a new error value and wording in every locale for a rare, explicit act by a moderator.

## Checked, no finding

- **Require Moderation on edits:** the moderator right is asked at save, the status is checked under the row lock, and mentions wait for `published`. Status-only transitions skip the content rule, so old rows with a non-Giphy address can still be hidden and deleted.
- **`viewer_uuid:`** hands over only that user's own `pending` rows; an anonymous reader matches nothing. Reply and reactions are refused on the server too.
- **`text_transform`** runs once per submit, before every check. Raises, throws, exits, non-strings and invalid UTF-8 keep the text.
- **Images:** `///host`, `////host`, `http:/host` and `https:host` are refused as well as the backslash and control-character forms.
- **Settings form:** every checkbox has its hidden `false` input, so unticking reaches `change_settings`.
- **Link patterns:** the precedence Add relies on (handler, module template, setting) matches core's `ResourceLinks`.
- **Reply carrying the draft:** the top-level box is not rendered while a reply is open, so two editors never share one draft.

## Tests

Three added in `context_hardening_test.exs` (`detach_comment_media/3 refusals`); all three fail on the PR's own code and pass with the fix.

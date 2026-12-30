# PR #62 — Fix freeing an attachment that is all a comment shows

**Reviewer:** Claude
**Author:** Max Don (mdon)
**Reviewed:** 2026-12-30, head `ebd5ef5`, merged locally onto `main` `2102f83` (the PR was open, based on `8551d8b`)

The one-step way out is the right answer to COM-1: until now a moderator had to delete the
comment, open it again and only then remove the file. The findings marked fixed are fixed in the
merge commit that adds this file.

## Findings

### BUG - MEDIUM: the comment was deleted before anything was checked (fixed)
`delete_and_detach_attachment` called `delete_comment/2` and then `detach_comment_media/3`, in two
transactions. When the second one refused, the comment was already gone (host callback fired,
quote removed from mention notifications for good) and the page said only "Could not remove this
attachment". A file uuid the comment does not carry was enough.

### BUG - MEDIUM: a stale window deleted a comment that shows more than the file (fixed)
Whether the attachment is all the comment shows was decided when the window was drawn, never at the
click. An author adding text meanwhile lost the comment, although the confirmation said it showed
nothing else.

Both are fixed by `PhoenixKitComments.delete_comment_with_attachment/3`: one transaction under the
comment row's lock, both changes or neither. It answers `:not_found` for a foreign file and
`:other_content` when the comment shows something else by now; the window then says that nothing was
deleted and reloads. The callback, the broadcast and the two audit entries run after the
transaction, and a thread is told once (`:deleted`) instead of twice.

### IMPROVEMENT - MEDIUM: the "only content" rule was written twice (fixed)
The page had its own copy (`attachment_is_all_content?/1`) of the rule `detach_comment_media/3`
applies. If the two drift apart, the page offers a button the context refuses. The page now asks
`PhoenixKitComments.attachment_only?/1`, which uses the context's rule.

### NITPICK: a refused Remove attachment left the wrong button in place (fixed)
With the text gone since the window was opened, Remove attachment answers "Delete the comment first"
but the window kept offering the same button. It now reloads and offers the one-step one.

### NITPICK: the window stayed open on an empty comment (fixed)
After the deletion it had no text, no file and nothing left to do but Restore. It closes, as after
Delete.

### IMPROVEMENT - MEDIUM: restoring an emptied comment publishes a blank one (not changed)
Known from the PR #61 and 0.11.0 reviews, and easier to reach now that one click leads there.
`restore_comment/2` cannot refuse every blank comment, because `:allow_empty_content` comments are
blank on purpose and the row does not record which kind it is. A mark set when the file is taken off
would tell them apart; that is a decision about what the row stores, so it is left to the maintainer.

## Merge notes

- Only the gettext catalogs conflicted. `main`'s were kept and re-extracted, and the PR's three
  strings carried over in every locale. One string is new
  ("The comment has changed and shows more than this attachment now. Nothing was deleted.").
- The mint 1.12.2 bump was already on `main` (`0d0347e`).

## Checked, no finding

- The event checks the page's permission and reads the comment through a fresh moderation rule, as
  every other write there does.
- The status is changed before the media row is removed, so the changeset's content rule still sees
  the attachment.

## Tests

Four added in `context_hardening_test.exs` (side effects once, foreign file, content added since,
already deleted) and two in `moderation_live_test.exs` (stale window both ways, crafted file uuid).
Full suite: 680 tests, 0 failures. The checks of `mix precommit` pass.

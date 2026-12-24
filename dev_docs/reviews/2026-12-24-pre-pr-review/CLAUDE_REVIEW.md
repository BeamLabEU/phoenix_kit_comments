# Pre-PR review of the local change set (2026-12-24)

Scope: `git diff upstream/main...main`: the `text_transform` hook on the comment box and
the moderation page never showing an organization's placeholder email. Reviewed with
the projects module, its first user. Seat: codex (GPT-6.3-Astra); every finding checked
in the code.

## Findings

- `:write` is applied once on the new-comment, reply and edit paths, before validation;
  `:edit` to the edit box and to picked suggestions; user mentions pass through
  unchanged: checked, sound.
- `author_label/2`: the moderation queries preload whole users, so
  `User.delivery_email/1` sees `managed_by_members` and `contact_email`; no other place
  prints `user.email` for display: checked, sound.
- Nothing to fix in this repo.

## For Max

- The published comments 0.9.0/0.10.0 crash with core 3.13.0 when attachments are on
  (`AudioRecorder` mounted without the assigns core reads); the fix is in this repo's
  `main` and needs a release (see the projects review).

## Tests and gate

No code change in this pass, so no new test run. `mix precommit` on the Hex lock: passed.

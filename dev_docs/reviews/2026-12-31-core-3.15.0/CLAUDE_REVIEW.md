# Recently merged work against core 3.15.0

**Reviewer:** Claude
**Reviewed:** 2026-12-31, `main` since 0.11.0: PR #61's follow-ups, PR #62, the direct commits on who can
be mentioned (`d7310fa`, `ce5cc3b`) and on the mention list's photos (`2102f83`), against the released
core 3.15.0 and Leaf 0.18.3. PR #64 has its own review.

The findings marked fixed are fixed in the merge commit of PR #64, which also raises the core floor to
`>= 3.15.0 and < 4.0.0`.

## Findings

### BUG - MEDIUM: a mention could be lost when a held comment is approved (fixed)
On approval `mentionable/1` is asked with the author's scope read from the database. With core's role
switcher on, `Scope.for_user/1` narrows that to the author's default role, so a mention written under
another role was dropped without a word. Core reads such a scope with every role held since 3.15.0
(`Mentions.viewer_scope/1`), because there is no session to ask; this module now does the same. The
test fails without the fix.

### IMPROVEMENT - MEDIUM: probes for a core below the floor (fixed)
- `Mentions.Live.answer/2` was looked up at runtime and called with `apply/3`, with a branch that left
  the plain textarea without mentions. It is a plain call now, and its tests always run.
- `only:` was passed beside `people:` for a core that did not know the latter.
- Leaf's `notify` was detected from its attribute declarations. Every Leaf of the floor has it; only the
  `:leaf_notify` switch stays.

### IMPROVEMENT - MEDIUM: Gravatar photos were kept out of the `@` list (fixed)
Leaf hid the initials behind the picture, so a person without a Gravatar was an empty circle. Leaf
0.18.3 keeps the initials under it, so the exception is gone. Core still gives the address, a hash of
the email, only to a viewer with `users` access; the test now covers both kinds of viewer.

### NITPICK: `mentionable/1` and `mention_records` were missing from `AGENTS.md` (fixed)

## Checked, no finding

- **Leaf 0.18's `content`.** 0.18.1 replaced the document whenever `content` changed, which threw the
  caret in this composer; 0.18.3, the lowest core 3.15.0 accepts, undid that. The edit form's editor id
  carries the comment's uuid, so it needs no `document_key`.
- **Core no longer notifies people who cannot open the record.** That goes by the handler's
  `visible_resource_uuids/2`, as before, so people listed by `mentionable/1` without a role are still
  notified when the handler has no such callback or lets them see the record.
- **PR #62's `delete_comment_with_attachment/3`** uses nothing that changed in core.
- Between 3.14.1 and 3.15.0 core did not touch `ResourceLinks`, `ResourceFolders`, `Actor`, `Scope`,
  `UserInfo`, the audio recorder or the CSP helper.

## Verification

On the Hex lock (core 3.15.0, Leaf 0.18.3): 694 tests, 0 failures. Every step of `mix precommit`
passes (forced compile with warnings as errors, unused deps, `hex.audit`, format, `credo --strict` over
all 76 files, dialyzer); the steps were run one by one.

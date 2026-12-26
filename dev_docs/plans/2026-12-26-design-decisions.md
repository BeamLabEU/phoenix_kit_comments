# Design decisions (2026-12-26)

Leftovers from the general review of PR #61, settled with the external AI panel.
Panel: codex (GPT-6.3-Astra), grok (Grok 4.7), vibe (Mistral Large 4), kimi (K3.1 Pro; its first run stopped after CS7 and was rerun on the rest), agy (Gemini 4 Neon; its first run was refused a tool permission and was rerun told to use no tools). Each seat gave a verdict per item on a brief with file:line context; decisions below follow the arguments, not the vote count. Items marked **Max** are not built: they are data-model, hard-to-undo or visible security/policy calls.

| # | Question | Decision | Why |
|---|---|---|---|
| CM1 | Edits under Require Moderation go public at once | A non-moderator's edit of a comment goes back to pending; notice says it awaits approval | Otherwise approval can be bypassed by editing; mentions wait for approval too. |
| CM2 | Moderation never shows attachments | Attachments rendered in the moderation modal (thread renderer reused) | No blind approval. |
| CM3 | A comment's file can never leave the library | Logged moderator detach in the modal (also on deleted comments; refused when it is the only content of a live comment); moduledoc corrected | Smallest path to the outcome; FK protection kept. |
| CM4 | Reply drops typed text but carries files/GIF | The whole draft (text, files, GIF) moves into the reply box | Nothing lost (codex, vibe; grok preferred clearing all, outweighed: losing typed text is the worse failure). |
| CM5 | Restore fires no callback | Docs only: callbacks cannot carry a tally, use count_comments/3 | No host keeps a tally; API addition when one asks. |
| CM6 | Hidden comment's text stays in mention notifications | **Max** (not built): seats agree on calling forget_source on hide, but it permanently rewrites notifications people already have | Hard to undo; owner's call. |
| CM7 | Link Patterns tab misreads module types, Add silently replaces | Module-declared templates count as linked; Add refuses an existing type and points to Edit | Local fix, no core change. |
| CM8 | Default read functions include pending/hidden | **No change** here; callers in catalogue/manufacturing/warehouse/projects should pass status: "published" (follow-ups) | Changing the default silently changes a public API. |
| CM9 | comments_max_depth 1 = no replies | **No change** (documented) | Redefining it would enable replies on flat sites. |
| CM10 | Reactions roll back a host transaction on :not_found | Returned as a value | Consistent with the moderation refusals. |
| CM11 | Counter vs transformed length | Specific "too long once expanded" error with final length and limit | Explains the refusal, no per-keystroke host call. |

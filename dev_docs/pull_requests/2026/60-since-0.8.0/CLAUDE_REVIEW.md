# Claude Review — everything since 0.8.0

**Reviewer:** Claude
**Range:** `v0.8.0..7191ca0`: PR #60 (Leaf CSP nonces), the direct commits around it (`data-pkc-img-error` for the cropped moderation thumbnail) and two dependency bumps (PhoenixKit 3.11.0 and Leaf 0.14.1 in the lock)
**Reviewed:** 2026-12-06

PR #60 already has Codex and Mistral reviews and a follow-up. This pass reads the combined diff against the 0.8.0 tag as it will ship, and raises the core floor to 3.11.0 as requested.

## Findings

### BUG - MEDIUM — struck text and tables showed as literal `~~` and pipes (fixed, pre-existing)
The composer renders Leaf with `preset={:advanced}`. Its toolbar writes `~~strikethrough~~` and GFM tables. `Web.Markdown.render_markdown/1` drew comments with plain `MDEx.to_html/2` and no extensions, so readers saw the raw tildes and pipes instead of what the writer saw. Leaf 0.14 (Leaf #17) fixed this for its own server render and added `Leaf.Markdown.to_html/2`: MDEx plus `strikethrough` and `table`, a single tilde kept a tilde, a table drawn only when no text is lost, and an empty line kept. Core 3.11 makes Leaf `~> 0.14` a hard dependency, so with the new floor that renderer is always present. `render_markdown/1` now calls it with the same `render:`/`sanitize:` options. The sanitiser and the `<img>` restriction still run on its output. `comment_markdown_styles/1` gains table rules. Tests (`markdown_test.exs`): strikethrough and table, a single tilde, an empty line, and "the extensions open no way around the sanitiser".

Behaviour note: blank lines beyond the one between blocks now render as empty paragraphs, as the composer shows them. This adds no way to stretch a thread that a comment did not already have, since raw `<br>`/`<p>` were always allowed through the sanitiser.

### IMPROVEMENT - MEDIUM — core floor raised to 3.11.0; fallbacks it makes dead removed (done)
`>= 3.11.0 and < 4.0.0`. Everything these fallbacks probed for is in the floor:
- `Web.CSP.nonce/1` now calls `PhoenixKitWeb.CSP.nonce/1` directly (3.10) instead of `apply/3` behind `Code.ensure_loaded?`. The helper stays as the single seam that turns `""` into `nil`, and `csp_inline_tags_test.exs` still keeps core's module behind it.
- `forget_mentions/1` calls `PhoenixKit.Mentions.forget_source/2` directly.
- The mention chip always uses core's `UserInfo.person_chip/1`. The module's own fallback chip is removed (`own_mention_chip_html`, `inline_avatar`, `chip_avatar`, `mention_chip`, about 80 lines).
- Tests: the `Code.ensure_loaded?(PhoenixKitWeb.CSP)` branches in `test_host_live.ex`, `test_router.ex`, `csp_nonce_test.exs` and `leaf_csp_test.exs` are gone, and so is the "older Leaf has no `style_nonce`" branch (the floor's Leaf 0.14 has it). The nonce cases can no longer be silently skipped.
- `core_pin_conformance_test.exs` admits 3.11.0 to 3.99.9 and rejects 3.5.0 and 3.10.x.
- AGENTS.md, README and the `mix.exs` comment are updated for the new floor. A stale README note about `RemovalGuard` needing a newer core is removed. The install snippet now reads `~> 0.9` (it said `~> 0.6`).

### NOTED — core 3.11's paste-to-upload does not collide with the composer's paste hook
Core 3.11 adds a document-wide `paste` listener that uploads clipboard files into any visible `[phx-drop-target]`. The composer has no `phx-drop-target`. Its `PhoenixKitCommentsPasteFiles` hook listens in the capture phase on the wrapper and calls `preventDefault()` on every file paste it handles or refuses. Core's listener returns early on `defaultPrevented`, and it leaves a paste with text in an editor or text field alone, as our hook does. With another drop target on the host page, a file pasted into the composer is still ours alone.

### NOTED — `data-pkc-img-error` kept rather than switched to core's `data-pk-img-error`
The floor now has core's listener, but the module's own stays. It is namespaced, tested (`comments_hooks_test.cjs`), and keeps the attribute's meaning in this bundle's hands. The comments that justified it by "the core floor lacks core's" are reworded. A removed or hidden `<img>` comes back on a LiveView patch of its parent and is disposed of again when its `error` fires. That is acceptable for a thumbnail.

### NOTED — PR #60 itself
The two Leaf renders pass both nonces. Both go through `<.live_component module={Leaf}>`. `csp_inline_tags_test.exs` checks every Leaf render, and `leaf_csp_test.exs` covers a composer opened after connect, the edit form, the dead render and the no-nonce case. No issues beyond the earlier reviews' findings.

### NITPICK — `leaf_notify?/0` detection is now always true (left)
Every Leaf at the floor has `notify`, so the detection from Leaf's attr declarations always answers true. It stays because the `:leaf_notify` config override is how the tests exercise both sides with one Leaf, and the cost is one read of Leaf's component metadata per update.

## Gate
- `mix test`: 531 tests, 0 failures. Integration suite included, none excluded.
- `mix precommit`: compile `--warnings-as-errors`, `deps.unlock --check-unused`, `hex.audit`, format check, `credo --strict` and dialyzer all clean.

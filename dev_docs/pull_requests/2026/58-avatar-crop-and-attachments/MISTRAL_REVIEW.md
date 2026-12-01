# Mistral Vibe Review — PR #58

**Reviewer:** Mistral Vibe
**PR:** Avatar crop in the comments list; Cancel on the reply box; more attachment types (merged in `78be745`)
**Reviewed:** 2026-12-01

Read the full merge diff (`55baf7e..78be745`) against the current tree, the core floor rules in AGENTS.md, and the locked deps (`phoenix_kit` 3.10.0, `leaf` 0.13.7).

## Findings

### BUG - MEDIUM — the cropped thumbnail `<img>` relied on core's `data-pk-img-error`, which the core floor does not have (fixed)
`resource_chip_body/1` in `lib/phoenix_kit_comments/web/index.ex` rendered the cropped thumbnail (`:thumb_style`) as `<img … data-pk-img-error="remove">`. Core's declarative `data-pk-img-error` listener lives in `phoenix_kit.js` and is newer than this module's core floor (`:phoenix_kit >= 3.5.0`); AGENTS.md forbids `data-pk-*` in this module's markup for exactly that reason, and the bundle's own DECLARATIVE HANDLERS comment says so. On a floor core a broken cropped thumbnail showed the browser's broken-image glyph inside the chip (the commit message of `67dbb1b` accepts this degradation for the cropped branch only). The module's own pattern — a `data-pkc-*` attribute plus a delegated capture-phase listener in `phoenix_kit_comments.js` — covers it on every core.

Fixed: the `<img>` now carries `data-pkc-img-error="remove"`, and the bundle's DECLARATIVE HANDLERS gained an `error` listener (capture phase, because `error` does not bubble) handling `"hide"` and `"remove"`, mirroring core's semantics. The CSP source test's pinned `data-pkc-*` set now includes `data-pkc-img-error`, the moderation LiveView test asserts the attribute on the cropped chip, and `test/js/comments_hooks_test.cjs` covers hide/remove/no-op and the capture-phase installation count. AGENTS.md's handler list mentions the new attribute.

### Reviewed, no finding
- `Attachments.accept/0` centralises the `allow_upload` accept list; the JS bundle keeps no second extension list, so the two cannot drift. `content_type/2` only substitutes a MIME type when the browser's is empty or `application/octet-stream` and the extension is on the list — a typed recording keeps its type. `MIME.from_path/1` answers for every listed extension.
- `cancel_staged_files/1` on `cancel_new_comment` and on a resource change: cancelling a composer now also cancels its staged uploads (previously only a resource switch did).
- The reply box's ctx drops `:uploads` and the template re-adds the live `@uploads`, so the reply form follows upload progress without the whole-assigns handoff.
- "Cancel" on the reply box (was "Hide"), "Upload a file"/"Record audio" menu labels.
- The gettext churn is a mechanical re-sort of the catalogs; `gettext_test.exs` guards placeholder and plural correctness.

## Gate

`node --test test/js/comments_hooks_test.cjs` — 22 pass. `mix precommit` — clean (see FOLLOW_UP.md).

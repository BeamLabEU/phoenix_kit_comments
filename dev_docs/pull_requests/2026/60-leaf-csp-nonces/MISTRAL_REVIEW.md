# Mistral Vibe Review — PR #60

**Reviewer:** Mistral Vibe
**PR:** Fix Leaf editor rendered without the page's CSP nonces (merged in `280e6b7`)
**Reviewed:** 2026-12-01

Read the merge diff (`734da94..280e6b7`) and verified every claim against the locked deps: `phoenix_kit` 3.10.0 (`deps/phoenix_kit/lib/phoenix_kit_web/csp.ex`) and `leaf` 0.13.7 (`deps/leaf/lib/leaf.ex`).

## Findings

### No bugs — the claims check out against core 3.10.0 and Leaf 0.13.7
- `PhoenixKitComments.Web.CSP.nonce/1` feature-detects `PhoenixKitWeb.CSP.nonce/1` (present in core 3.10, absent at the 3.5.0 floor) and normalises `""`/non-binary to `nil`. Core's `nonce/1` reads the process dictionary, which `put_nonces/1`, `live_session/1` (the `session: {PhoenixKitWeb.CSP, :live_session, []}` form) and `on_mount/4` keep populated — exactly the three paths the README/AGENTS.md tell a host to wire.
- Both Leaf renders in `CommentsComponent` (composer ~line 2658, edit form ~line 3542) pass `script_nonce={… || ""}` and `style_nonce={…}`. In Leaf 0.13.7 `script_nonce` defaults to `""` and `style_nonce` to `nil`, so the `|| ""` / `nil` fallbacks are no-ops there; on Leaf < 0.13.5 (no `style_nonce` attr) `<.live_component module={Leaf}>` ignores the extra attr silently and puts `script_nonce` on the `<style>` too (`loading_state_style_tag/2` uses `@style_nonce || @script_nonce`). The source test's `@component_tag`/`@leaf_mention` counting (renders == mentions, after doc/comment blanking) pins exactly two renders and both nonced.
- Leaf always renders `nonce="…"` on its inline `<style>` and bundle-check `<script>` (even `nonce=""`), so the "without a nonce" integration test's `[""]` expectations hold on every supported Leaf; with a `style_nonce`, Leaf moves inline `style` attributes to `data-leaf-style` (`strict_styles`), which the connected test asserts both ways.
- `test_router.ex`: the test `:browser` pipeline really lacks `fetch_query_params`, so the `:host_page` pipeline is what makes `?open=1` reach the dead render; `session: @csp_session` degrades to `%{}` when core has no CSP module. `test_host_live.ex` adds the `on_mount` half conditionally — plain `use Phoenix.LiveView` does not get core's automatic hook.

### NITPICK — chained boolean comparison in `leaf_csp_test.exs` (fixed)
`assert attrs != [] == @leaf_style_nonce?` parses as `(attrs != []) == @leaf_style_nonce?` only because `!=`/`==` are left-associative; parenthesised now so the intent is explicit.

## Gate

`mix precommit` — clean (compile `--warnings-as-errors`, format check, credo `--strict`, dialyzer, hex audit, full test suite with Postgres; JS hook tests included). See FOLLOW_UP.md.

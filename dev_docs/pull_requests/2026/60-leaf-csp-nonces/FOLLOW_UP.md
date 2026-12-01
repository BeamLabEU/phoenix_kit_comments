# PR #60 follow-up

- The rendered tests check the stylesheet on every supported Leaf and the diagnostic script on versions that declare the bundle check. With CSP-capable core, the tests exercise the legacy script-nonce fallback as well as separate style and script nonces.
- Each source assertion stops at the closing brace of its own attribute. A regression case puts the correct helper in a different attribute.
- The README now places the host nonce assignment before PhoenixKit's integration plug.
- Mistral Vibe review (2026-12-01): claims verified against core 3.10.0 (`nonce/1`, `live_session/1`, `on_mount/4`, `csp_nonce_assign_key`) and Leaf 0.13.7 (`script_nonce`/`style_nonce`/`bundle_check`; the inline tags always render a `nonce` attribute, empty when unset). One nitpick fixed: the chained `!= [] == @leaf_style_nonce?` assertions in `leaf_csp_test.exs` are parenthesised.

All 527 tests passed with PostgreSQL and the dependency versions locked on main. The four CSP integration tests also passed with the Leaf 0.4.1 renderer loaded in a separate test process. The full precommit gate passed, including the Hex audit and Dialyzer.

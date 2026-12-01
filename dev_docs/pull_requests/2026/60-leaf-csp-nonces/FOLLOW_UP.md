# PR #60 follow-up

- The rendered tests check the stylesheet on every supported Leaf and the diagnostic script on versions that declare the bundle check. With CSP-capable core, the tests exercise the legacy script-nonce fallback as well as separate style and script nonces.
- Each source assertion stops at the closing brace of its own attribute. A regression case puts the correct helper in a different attribute.
- The README now places the host nonce assignment before PhoenixKit's integration plug.

All 527 tests passed with PostgreSQL and the dependency versions locked on main. The four CSP integration tests also passed with the Leaf 0.4.1 renderer loaded in a separate test process. The full precommit gate passed, including the Hex audit and Dialyzer.

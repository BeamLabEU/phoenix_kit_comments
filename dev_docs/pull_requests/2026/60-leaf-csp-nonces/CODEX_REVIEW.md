# PR #60 review

Both production editor paths pass the host's script and style nonces through the existing CSP helper. New comments and replies share the composer. Editing an existing comment uses the second Leaf render.

- **BUG - MEDIUM**. The no-nonce integration test expected a diagnostic script on every supported Leaf release. Leaf 0.4.1 renders only the loading stylesheet, so this assertion could fail on a working installation. The connected and initial-render tests also skipped older Leaf releases that can use the script nonce for the stylesheet.
- **IMPROVEMENT - MEDIUM**. The source check could accept a missing nonce value when a different attribute on the same line called the expected helper.
- **NITPICK**. The host setup instructions covered the connected live session but omitted the browser plug ordering needed for the initial HTTP response.

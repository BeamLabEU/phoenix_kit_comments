# PR #51 — Record voice notes with core's `<.audio_recorder>`

**Reviewer:** Claude
**Author:** Sasha Don (alexdont)
**Reviewed:** 2027-01-01, late: merged 2026-11-06 as `ca7bcaa`, read against `main` `c166b7b` and core 3.15.0
**Verdict:** sound; two leftovers fixed in the commit that adds this file

Replaces this module's own recorder hook with core's, recording into the composer's `:attachment`
upload. Later commits already fixed the recorder's id (built from the CID, unsafe in a selector), and
dropped the probe for older cores.

## Findings

### IMPROVEMENT - MEDIUM: the recorder skipped core's attr defaults (fixed)
The PR mounted it as `<.live_component module={AudioRecorder}>`, because the module was reached through
a probe. That form gets none of the function component's defaults, so every attr core adds is one this
page does not pass: core 3.13.0 added three and the page crashed (patched in `0d72bff` by listing them).
Core has since added defaults in `mount/1`, and the probe is gone, so the reason for the raw form is
too. It is `<.audio_recorder>` now, passing only what differs from the defaults. `AGENTS.md` says so.

### IMPROVEMENT - MEDIUM: "Send" did not send (fixed)
The button that ends a recording said "Send" with a paper plane, the icon the Post button beside it
has. It only stages the clip; the comment still has to be posted. Core added `send_label`, `send_icon` and
`sending_label` for a page that attaches the clip. It says "Attach recording" with a paper clip now, and
"Attaching…" while the clip is handed over. Both are translated in every catalog; a test checks them.

### NITPICK: posting while still recording drops the clip (not fixed)
A successful post closes the composer, which removes the recorder, and core's hook throws away an
unfinished recording without a word. It was the same with the old hook. This module cannot tell that a
recording is running (`recorder_started` goes to core's component), so a guard needs a signal from core
first. The clearer button makes the mistake less likely.

## Checked, no finding

- **Reasons from the browser** are mapped to a fixed set by core before they reach `error_message/1`,
  so a client cannot put its own text in the notice.
- **Two threads on a page:** each Record item targets its own recorder, and the clip goes to the file
  input of its own form (by the upload's ref).
- **Limits:** the upload accepts `audio/*`, which `:native` needs, and its size and count limits apply
  to a clip as to a picked file.
- **The old hook** is gone from the bundle, its tests and its catalog entries.

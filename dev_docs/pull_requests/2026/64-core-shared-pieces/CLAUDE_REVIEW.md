# PR #64 — Use core's shared pieces: migration reader and components

**Reviewer:** Claude
**Author:** Max Don (mdon)
**Reviewed:** 2026-12-31, head `72fc7c3`, merged locally onto `main` `288dc0e` (the PR was open)
**Verdict:** merged, on core 3.15.0, which carries everything it needs

The migration reader is PR #63 unchanged; its review is in `../63-module-chain-reader/`. The findings
marked fixed are fixed in the merge commit that adds this file.

## Findings

### Blocker: the PR needed a core that was not released (fixed)
It left the floor at 3.14.1, where `ModuleChain` does not exist. Core 3.15.0 is out; the floor, the
lock, the pin test, `README.md` and `AGENTS.md` are raised to it here.

### IMPROVEMENT - MEDIUM: the version tests were skipped by default (fixed)
The tag `needs_unreleased_core` came along from #63. It and the `test_helper.exs` change are left
out, and the missing test (an unreadable version raises) is added.

### IMPROVEMENT - MEDIUM: the grid cards kept the old hand-built badge (fixed)
The table and the comment window moved to `<.status_badge>`, but the cards of the same list still
glued a `<span>` together with `raw/1`, so the badge differed between the two views. One
`comment_status/1` draws all three now.

### NITPICK: a two-word status could break in a table cell (fixed)
`status_badge` wraps by default; core's docs ask for `wrap={false}` in table cells. Set for all three.

### NITPICK: the badge test did not see the table (fixed)
Its pattern matched the exact old class list, which only the card still had, so the table's badge was
no longer checked. It now expects one translated badge in the table and one in the card.

## Checked, no finding

- **Comment times.** Core's `TimeAgo` hook rounds as the removed one did (3590 s is "1 hr."), rewrites
  the text after every patch and takes the comments backend's locale. The element keeps its id. The
  wording changes are core's choice: "1 day ago" for "yesterday", no year for this year's dates.
- **The site must reload `phoenix_kit.js`.** An older copy ignores the locale and writes English
  "5m ago". Said in the changelog.
- **The pager** builds the same patch links and shows the same page window, plus Prev and Next.
- **Counters and empty state:** same values, same translations, the scoped note keeps its id.
- **Lock update:** `hex.audit` is clean.

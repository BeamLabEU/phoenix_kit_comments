# PR #65 — Add Ukrainian (uk) translation

**Reviewer:** Claude
**Author:** Tymofii Shapovalov (timujinne)
**Reviewed:** 2027-01-01, head `db8c233`; merged the same day at `cd41cf2`
**Verdict:** merged

One new catalog (247 texts), the locale added to `gettext_test.exs`, `README.md` and `AGENTS.md`. No
code.

## Findings

### IMPROVEMENT - HIGH: two texts are missing once it meets `main` (fixed in the PR)
Not the PR's fault: the fix of PR #51 (`../../2026/51-core-audio-recorder/`) adds two msgids in the
commit that adds this file. Without them `gettext_test.exs` fails for `uk` after the merge. Add:

```po
msgid "Attach recording"
msgstr "Прикріпити запис"

msgid "Attaching…"
msgstr "Прикріплення…"
```

Tried in a copy of `main` with this PR applied and these two entries added: `gettext_test.exs`, 37
tests, 0 failures.

## Checked, no finding

- **Every pair was read.** Meaning, case and gender agreement hold, and terms are the same throughout
  («вкладення», «схвалити», «гілка»). No Russian letters or mixed-script words.
- **Keys:** the same 247 as the template at the PR's base, `msgctxt "mentions"` included.
- **Plurals:** three forms and the standard Ukrainian rule. The genitive after "не більше" and "до"
  is right in each form (1 вкладення, 2 вкладень, 21 вкладення).
- **Placeholders** match in every entry and every plural form.
- **Texts that name a control** match it: "Use Edit" says the pencil icon, which is what the settings
  page shows; "the attach button" quotes its tooltip.
- **"Unknown" as «Невідомий автор»** is safe: the msgid is used only for a comment's author.
- **The name `uk`** is what core sets for `uk` and `uk-UA`, and core has its own `uk` catalog.
- **It merges cleanly** onto `main`.

## Update at `cd41cf2`

The author merged `main` into the branch and added both entries as proposed above. Nothing else in the
PR changed, so it was merged as it stands.

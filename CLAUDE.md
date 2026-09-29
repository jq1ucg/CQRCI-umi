# Notes for Claude Code sessions on this repo

See `DEVENV.md` for build/dev-environment setup (Qt6 LCL build, headless
Xvfb+xdotool GUI test setup, MariaDB, etc).

## Pending decision: same-day cross-contest false "worked" marking (on hold)

Status: **on hold — do not implement until the user explicitly decides**,
raised 2026-09-23 after PR #24 (commit `7566917` on `main`).

### Background

PR #24 fixed `TdmData.IsCallWorkedInContest` (Band Map's contest-worked `*`
marker, `src/dData.pas`) to mirror `TdmUtils.WkdCall`'s (`src/dUtils.pas`)
own dupe rule exactly: match by `qsodate >= "Dupe check from"` date, band,
optionally mode — **no `contestname` filter**. This was necessary because
the previous contestname-strict version could silently disagree with what
Contest Window/New QSO's real DUPE check (`WkdCall`/`CheckDupe` in
`fContest.pas`) already flagged as a dupe (e.g. a multi-day contest whose
name carries that day's date), causing the Band Map's `*` to go missing
even though the station genuinely was a dupe.

### The tradeoff the user flagged

`WkdCall` scopes only by a **date** (`DupeFrom`, `yyyy-mm-dd`, no time
granularity, no `contestname` check at all) — this is a pre-existing
property of `WkdCall` itself, not something introduced by PR #24. If the
operator runs **two different contests on the same calendar day**,
`WkdCall`/`CheckDupe` cannot tell them apart: a station worked in the
morning contest gets flagged DUPE (red bold Call field) in the afternoon's
different contest too. Since Band Map now deliberately mirrors `WkdCall`
1:1 (that mirroring was the whole point of PR #24 — never disagree with
Contest Window's own DUPE flag), the Band Map's `*` inherits this same
false-positive risk in that scenario.

### Options discussed, none yet chosen

1. **Leave as-is (current state).** Band Map stays byte-for-byte consistent
   with `WkdCall`/`CheckDupe`. The same-day-different-contest false
   positive is an existing, accepted limitation of the app's core dupe
   check, not new. Operator mitigation already exists today: update "Dupe
   check from" at the start of each new contest — though since it's
   date-only, it can't disambiguate two contests run the same day.
2. **Fix `WkdCall` itself** to add real contestname-scoping (or
   timestamp-level granularity) to the core dupe check. Bigger change:
   affects scoring/Status-grid dupe counts too, needs careful verification
   beyond just Band Map.
3. **Hybrid in `IsCallWorkedInContest` only**: match by contestname when
   the call was logged under the *same* contestname as now active, OR by
   the plain date-range rule when no *other* contestname was logged today.
   Keeps Band Map aligned with `WkdCall` in the common case but avoids the
   cross-contest false positive when it's detectable. Harder to explain to
   a user why the two indicators (Call field vs Band Map `*`) can diverge
   in that edge case, which cuts against the original design intent
   ("Contest Windowの設定に連動").

### Next step

Ask the user which of the above (or another approach) they want before
touching `IsCallWorkedInContest`/`WkdCall` again.

## Pending decision: upstream (OH1KH/CqrlogImproved devel) sync after 2026-09-01 (awaiting user)

Analysed 2026-09-29 against upstream `9c08860` (2026-09-26). Fork last synced up to upstream `ad8b830` (DXCC resolver, PR #15). Of the 16 later upstream commits: already in fork = `956b859 3a2edff 18830cc 6898b04 49eb48a`(callbook toggle, fork variant) and the dData part of `2becfb4` (QSLr date fix); no source change = `fc2a1b7 3664c62`.
Candidates (apply cleanly): `39dfc36` clublog bulk flag, `3af21da` WS Suite, `d16bc02` JTTY mode, `9fbb319` text fix. Conflicts: `03bfadd` (DB upgrade "if exists", small), `9ffde7c` (callbook GetNodeValue UTF-8), `2becfb4` remainder (fMain column order/window size, cosmetic), `0a0c6e6` (-r startup refactor in fNewQSO) and `9c08860` (WSJT remote immediate call info; depends on `0a0c6e6`). Do not apply anything until the user picks from the risk table given in chat. To re-fetch: `git remote add upstream https://github.com/OH1KH/CqrlogImproved.git && git fetch upstream devel` (upstream changelog numbers "(145)", fork uses "(143)" — adapt entries).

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

## Upstream (OH1KH/CqrlogImproved devel) sync status (closed out 2026-09-29)

Fork last fully synced to upstream `ad8b830`; since then applied (merged as PR #27, build 24, `(143)z`): `39dfc36`, `3af21da`, `9fbb319`, `d16bc02` (JTTY mode), `03bfadd` (dData drop-view part only; dUtils Nick gating already in fork, lfm window position skipped) and ONLY the JTTY branch of `9c08860` (`if (DiffCalls > 2) or (WsjtxMode='JTTY')` in fNewQSO.pas). Already in fork: `956b859 3a2edff 18830cc 6898b04 49eb48a`, dData part of `2becfb4`. Nothing to take from `fc2a1b7 3664c62`.
Decided 2026-09-29 by the user: SKIP `9ffde7c` (callbook UTF-8), `2becfb4` remainder (fMain layout) and `0a0c6e6` (-r startup refactor); also skip `9c08860` remainder (74 debug-substitution lines + raw UDP hex dump: user rule = no debug-code updates if they slow execution). Do not re-propose these unless upstream changes them again or the user asks. Next sync: only look at upstream commits newer than `9c08860` (2026-09-26).
Upstream changelog numbers "(145)", fork uses "(143)". Re-fetch: `git remote add upstream https://github.com/OH1KH/CqrlogImproved.git && git fetch upstream devel`.
Headless WSJT-UDP test: /tmp scripts were throwaway; method = send QDataStream Status (type 1) packets to 127.0.0.1:2237 after File > Remote mode for wsjt; count packets until Call field fills (FT8 = 4, JTTY = 1 after this change).

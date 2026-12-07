# Notes for Claude Code sessions on this repo

See `DEVENV.md` for build/dev-environment setup (Qt6 LCL build, headless Xvfb+xdotool GUI test, MariaDB).
Detailed per-build records, the optimisation backlog and the Wayland crash investigation were moved (verbatim) to `HISTORY-archive.md` (2026-12-07; grep it, do not read it whole). Phase summaries: `HANDOFF-phase1.md` (builds 117-122), `HANDOFF-phase2.md` (builds 123-125). Older history: `git log -p CLAUDE.md` before the commit after `64b6270`.
Keep this file SHORT: on each build update only the STATUS lines below (a few lines); put details in changelog / HANDOFF / archive.

## STATUS (2026-12-07)
- `main` = build 125 `(143)2c` after PRs #104/#105 (phase 2 done) plus HANDOFF/CLAUDE.md commits; working branch `claude/contest-opt-4`. Merge ONLY on AO's "マージせよ".
- PHASE 2 (contest tally definitions in external files, builds 123-125): rule engine `src/uContestRule.pas`, samples in `contests/` embedded via `tools/gen-contest-defaults.py` -> `src/uContestRuleDefaults.pas` (REGENERATE after changing `contests/` or `tools/*-editor.html`), layout JSON `src/uMultLayout.pas`, editors `tools/contest-def-editor.html` / `tools/multi-layout-editor.html`, tests `tools/contest-rule-tests/crtests.pas` (126 checks). Version numbering: build suffix `2a`..`2z`, `2ba`..`2bz`, `2ca`... (`2az` -> `2ba`); `cBUILD` keeps counting (next 126). Not done: mode split / recent highlight, Makefile install of `contests/` + `tools/`, layout HTTP option, AO-machine and real-data check. ALL JA/FD/6D/ACAG run through rules; Shizuoka/Yamaguchi/Mie/QRP/MWC/NAC/SRAL still hard-coded.
- PHASE 1 (builds 117-122, merged): contest window speed-up + ACAG Mult Table (`uAcagMult/uAcagDb/fAcagView`). Open backlog (AO decides): C, E, F, H, I, J (details in HANDOFF-phase1.md §4 / archive). Decided NOT to do: ClearAll list-rebuild minimisation, trailing `Application.ProcessMessages` removal.
- Other builds in the archive: 107 (CW Alt+S/Alt+C), 108 (`LastFKey` F-key stuck fix), 109 (`TCWHamLib` reconnect, `CW-NG`), 110/111 (RBN/Band map speed-up, caches `InvalidateWorkedCaches`/`CachedCountry`).
- OPEN (ON HOLD): CW Messages overwrite -> SIGSEGV in Qt Wayland `QWaylandXdgSurface::requestActivate` on AO's labwc/Qt 6.10 machine; `QT_QPA_PLATFORM=xcb` avoids it. Options A xcb workaround / B force xcb in `cqrlog.lpr` (recommended) / C symbol build to find the caller / D Qt report. Do not implement until AO picks.
- Upstream sync (OH1KH/CqrlogImproved devel): only commits newer than `040750b` (2026-11-19). Skipped on purpose: `338830b`, `d2b452b`, `32cf4b4`, `a3f9dc9`, `f5ca855`, `8399f2c`/`6a21cd1`, `0c59976` (needs `cd91f66`).
- AO's machine: Orange Pi 5 Pro (aarch64, Armbian, LXQt Wayland labwc, Qt 6.10, LCL 5.99), source ~/src/CQRCI, builds with `lazbuild --ws=qt6 -B cqrlog.lpi` (NOT make), strip + `sudo install` to /usr/local/bin/cqrlog. `cqrlog.lpi` has GenerateDebugInfo False; debug output is gated by DebugLevel.
- Data model additions: `cqrlog_main.runsp` (R/S/''), `.sota`, `.pota`, `log_changes.ignorelog`, indexes `callsign_qsodate_band`, `contestname_band`; all by idempotent checks in `OpenDatabase` (no `cDB_MAIN_VER` bump after 22 on purpose).
- Known, not fixed: New QSO Ctrl+I does not open Details; QSO list Shift+F10 opens Qt menu; RBN text "Disconected"; Contest window raises itself after Save; Contest `FormKeyDown` lacks F-key repeat guard; red dupe field re-judged only on Call input/exit; ContestDupe closes shared `dmData.W`.
- Unverified on real hardware (say so when relevant): Band map follow with a real rig, ARM/Wayland behaviour of builds 110-125, WSJT-X UDP / fldigi XML-RPC RUN/S&P, real RBN, real JARL download, real contest data.
- Sandbox tooling in /tmp is lost on restart (mock_rbn.py, verify scripts, hamlib build); recipes are in the archive/HANDOFF files.

## Workflow conventions (user-established; follow unless told otherwise)
- Version display (build 41 `(143)zq`): `uVersion.BuildTag` = `#<cBUILD>/<cBUILD_SUFFIX> Build:<cBUILD>` (e.g. `#41/zq Build:41`) is shown in the New QSO status bar (panel 3, width 290) and in Help > About. On every build bump update `cBUILD`, `cBUILD_SUFFIX` (letters of the changelog entry) and `changelog.html` together. `cVERSION` itself is unchanged on purpose (used in HTTP agents, ADIF PROGRAMVERSION and the changelog-popup check).

- Branch: develop only on the session branch (currently `claude/contest-opt-4`). Flow: implement -> `lazbuild --ws=qt6 -B cqrlog.lpi` (expect 0 errors, 38 warnings since build 43) -> verify under Xvfb where feasible -> bump `cBUILD`/`cBUILD_DATE` in `src/uVersion.pas` + add a `src/changelog.html` entry (fork numbering `(143)x`, newest on top) -> commit -> push.
- Create a PR and squash-merge ONLY on an explicit "マージ"/"マージせよ". Afterwards: `git fetch origin main && git reset --hard origin/main && git push --force-with-lease origin <branch>`. A PR carries every unmerged commit on the branch (mention it to the user).
- Local pull instructions for the user's machine (ao@orangepi5pro, ~/src/CQRCI) use `git fetch` + `git checkout <branch>` + `git reset --hard origin/<branch>` (never plain `git pull`; the branch is force-pushed). Their local `main` once diverged (23 vs 2 commits); never touch it unasked.
- Design questions (behaviour choices, risk trade-offs): present options/tables in Japanese and wait for the user's pick; record open decisions in this file.
- User rule: skip debug-code-only updates if they could slow execution.
- Upstream sync delegation (2026-10-19, "upstreamの情報を取得して対応せよ、マージもOK"): when the user says this, fetch upstream, apply low-risk/clean commits (port by hand when upstream context depends on skipped `wsjtdebug`), skip debug-only and high-risk/conflict-heavy ones (`cd91f66`-style rework), verify by build (+Xvfb where feasible), bump version + changelog, then PR + squash-merge + reset/force-push without asking again, and report skipped items with reasons. For a risk-table request instead ("表で提示せよ"), only present and wait.
- Reply in Japanese, concise; summarise quantitatively when asked (line counts, conflicts, build result, measured behaviour).

## Test-environment gotchas learned (details in DEVENV.md §7 and tools/setup-qt6-headless-devenv.sh)

- Container restarts kill MariaDB and Xvfb: `service mariadb start; rm -f /tmp/.X99-lock; Xvfb :99 -screen 0 1400x900x24 &` (or re-run the setup script). `share/` (untracked, needed at runtime: images, ctyfiles...) must be recreated from the repo root dirs and `rm -rf share` before committing.
- Never `pkill -f cqrlog` (kills your own shell); use `pkill -x cqrlog`. Renaming the binary triggers a "several copies using different names" dialog: swap the file in place instead. Launching twice also triggers it.
- Headless click path: Open log (310,262) -> close "New log" notice (1009,236) -> File menu (40,28) -> "Remote mode for wsjt" (110,142); WSJT monitor window then covers New QSO (move it to 840,480). Window menu (132,28) -> QSO list (156,269) -> Filter menu (122,28) -> Create (150,49).
- Never `pkill -f <script name>` for a script you are running from the shell (same self-kill, exit 144); use `pkill -x <binary>` or kill by PID.
- `lazbuild` has no `--opt`; to try other flags copy `cqrlog.lpi` to a temp `.lpi` in `src/` (change OptimizationLevel / CustomOptions) and delete it afterwards - the binary is still written as `src/cqrlog`. A `-B` build also regenerates the tracked `src/cqrlog.res` (491 KB -> 12 KB): `git checkout -- src/cqrlog.res` before committing.
- The stop hook complains about untracked `share/` while a test needs it: add `share/` to `.git/info/exclude` (local only) instead of deleting it.
- Python pitfall: `open(p,'w').write(open(p).read()...)` truncates the file first; read into a variable before writing.

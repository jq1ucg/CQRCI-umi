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

## Band Map "*" missing for some worked calls (2026-10-24): cause = DupeFrom local date vs UTC qsodate; fixed in build 32 (see end of section)

User screenshot: JA7DNO / JE6DND are in the QSO list (40 m CW, today) but their fresh RBN spots (7023.00 / 7021.00) in the Band Map have no `*`. Code review (no repro; sandbox was reset, no build there) found DB check itself mirrors `WkdCall`, so a missing `*` means a gate/state condition: (1) `AddToBandMap` gate also requires `frmContest.cmbContestName.Text <> ''` and InsertQSO/EditQSO Mark requires saved `contestname <> ''`, but `WkdCall`/`CheckDupe` only need `frmContest.Showing` -> with an empty contest name there is a red DUPE but never a `*`; (2) slots already on the map are never recomputed when the Contest window is shown/hidden, `rbNoMode4Dupe`/`rbIgnoreDupes`/"Dupe check from" change, or QSOs are deleted/imported (`ClearContestWorkedCache` only runs in SaveQSO/EditQSO); (3) `DeleteAfterQSO` (default True) removes the slot after saving, so Mark only matters when that is off; (4) exact-call match (`JF6TWP/9` vs `/6`, `JK1ODF/1` vs `JK1ODF`) is by design like WkdCall; (5) `DupeFrom` later than the QSO's UTC `qsodate` also hides both red DUPE and `*`. Proposed fix F1 gate = Showing + not IgnoreDupes (drop name checks), F2 `RefreshContestWorked` on those events, F3 clear cache on delete/import/log open. Diagnostic: run `./cqrlog --debug=1 2>&1 | grep -a IsCallWorkedInContest` (prints call/band/mode/ModeSpecific/result). CONFIRMED CAUSE (user screenshot 2026-10-24): contest name `20261025-TokyoCW` (JST date), "Dupe check from" = 2026-10-25, but QSOs logged 21:03-21:24 UTC are stored with qsodate 2026-10-24 (UTC) < DupeFrom -> `qsodate >= DupeFrom` false -> no red DUPE (user: JA7DNO typed, not red) and no `*`; QSOs after 00:00 UTC do match, hence "sometimes". Pre-existing date-only rule of `WkdCall`, Band Map is consistent with it. Immediate workaround: set "Dupe check from" to the UTC date of the first QSO (10-24). Code options offered: hint/caption "UTC" on the button + default via UTC instead of local `now()` (fContest.pas:1393), or datetime-granular DupeFrom (bigger, touches WkdCall). F1-F3 above remain optional hardening. IMPLEMENTED + MERGED 2026-10-24 (build 32 `(143)zh`): option A+C = `TfrmContest.WarnIfDupeFromTooLate` (fContest.pas; runs on contest-name exit, after the date button, and once after FormShow via QueueAsyncCall; once per name+date; Yes = set DupeFrom to the first earlier QSO date, else OK warning when DupeFrom > UTC today), default DupeFrom = UTC today instead of local now(), button hint says UTC. Verified under Xvfb: stale 10-25 with a 10-24 QSO -> Yes/No dialog, No keeps date and call stays NOT red, Yes sets 10-24 and JA7DNO turns red bold; contest with no QSOs and DupeFrom > UTC today -> OK warning; correct date -> no dialog. Not done: datetime-granular DupeFrom (option B), F1-F3 hardening.

### Follow-up 2026-10-24 (build 33 `(143)zi`, pushed, NOT merged): stars still missing for recently worked calls (JS1PDC, JE7LYL, JJ1JPE...)
Real cause (reproduced with a mock telnet DX cluster + general_log): `dData.pas` `CreateDBConnections` wiring set `QCallInLogB.DataBase := BandMapCon` BEFORE `trQCallInLogB.DataBase := BandMapCon`; assigning a query's DataBase while its transaction still belongs to another connection (MainCon, from the preceding component loop) drops the query's Transaction and falls back to the connection default `trBandMapFil`, which is never ended -> `IsCallWorkedInContest`/`IsCallInLogB` read inside ONE endless REPEATABLE READ transaction (innodb_trx showed thread 'started' at the first check, general_log showed a single START TRANSACTION then only SELECTs and no ROLLBACK), so QSOs saved after the first check stayed invisible; calls worked before the first check got a star. Fix: set the transaction's DataBase first and `QCallInLogB.Transaction := trQCallInLogB` explicitly; verified START/SELECT/ROLLBACK per check and the star appears after save + respot. Audit of the same pattern (build 34 `(143)zj`): `QCallInLogR` (RBN monitor) had the identical wiring but `IsCallInLogR` has NO callers (dead code, like `IsCallInLogB`) -> reordered for consistency only. `W1`/`Qstate`/`CQ` (+`trW1/trQstate/trCQ` on WGMWCon) also fall back to the connection default `trW`, BUT their callers start/roll back explicitly (`trCQ.StartTransaction`, `trW1.StartTransaction`, `trQstate.StartTransaction`; those send START/ROLLBACK on the shared connection), verified with general_log: contest status cycles are wrapped in START/ROLLBACK and the QSO count updates right after a save -> NOT changed (making trCQ/trW1 really active could break unguarded `trCQ.StartTransaction` calls, e.g. fACAGMultTree). Diagnostic recipe: `set global general_log=1` and look at which thread runs the SELECT and whether START TRANSACTION/ROLLBACK surround each one; `select * from information_schema.innodb_trx` shows a stale long-running transaction. Thread ids = connect order Main, dbDXC, LogUpload, BandMap, RbnMon, WGMW, UpStat.

## UTF-8 audit of non-upstream code (2026-10-20): implemented in build 28 `(143)zd` and MERGED (2026-10-20); nothing pending

Done: EditQSO qth UTF8Copy, ADIF import record -> String + `_INTL` length in bytes (fallback chars), notes 256-char cap, WSJT free text/reminder/StoreClubInfo/SpacesFromRight UTF-8 fixes, form upload `=` split, QRZ/QRZCQ/HamQTH credential encoding, GetTagValue entities + PtrInt, `QuotedSqlStr`/`QuotedSqlLikeStr` (dUtils) used in SaveQSO/EditQSO/SaveComment/fGroupEdit/fFilter/fSearch, call-alert command split-then-substitute, ShowUsrUrl $MODE/$FREQ swap + ungated debug prints. Verified under Xvfb: save/group edit/filter/note with `\`, `'`, Japanese; ADIF `_INTL` import (new 2/2 rows with full 15-char name, old build imported 0/2); unit tests for entity decode, padding, `_INTL` logic, alert args.
Deliberately NOT done (user decision): #10 utf8mb4 migration (DB/connections stay `utf8`/utf8mb3: 4-byte emoji still rejected), #6 CW macro transliteration, #14 upload-path non-ASCII ADIF policy.
Lesson: do NOT set `NO_BACKSLASH_ESCAPES` in sql_mode - FPC's MySQL param binding then produced empty strings (ADIF import inserted blank rows). Escape in the app instead. Also a helper variable clobbering (`z` in getNextAdifTag) broke import once: always run the ADIF import GUI test (File > Import > ADIF, dialog Import button at (884,324)) after touching fAdifImport.pas.
Not fixed, noted: LIKE wildcards `%`/`_` typed by the user stay active; `ModeConvListsCreate` etc. untouched.

## utf8mb4 migration, plan C (2026-10-21): implemented in build 29 `(143)ze`, MERGED (2026-10-21); nothing pending

User chose plan C with "確認ダイヤログあり、バックアップ自動取得". Done: new DBs/tables `utf8mb4`/`utf8mb4_bin` (dData.pas CreateDatabase + 5 upgrade-step tables, dData.lfm cqrlog_common script + mysqld.cnf template), all connections `CharSet := 'UTF8mb4'` (7 in OpenConnections, getNewMySQLConnectionObject, uInternalConnection), mysqldump scripts in fDbSqlSel `--default-character-set=utf8mb4`, fDatabaseUpdate uses QuotedSqlStr. `TdmData.EnsureUtf8mb4(db)` runs at the top of `OpenDatabase` for cqrlog_common (once per run) and the opened log: information_schema check (idempotent, independent of cDB_MAIN_VER) -> Yes/No dialog -> `BackupDbBeforeConversion` (mysqldump/mariadb-dump found via `FileSearch` on PATH, password in MYSQL_PWD, `--result-file` to `~/.config/cqrlog/utf8mb4_backup/<db>_before_utf8mb4_<ts>.sql`, verified by exit status + "Dump completed") -> ALTER DATABASE + per-table `CONVERT TO utf8mb4_bin`. Backup failure => no conversion. "No" => asked again next open.
Verified under Xvfb (MariaDB 10.11): mb3_bin -> mb4_bin (common 8 tables, log 21 tables, 0.1 s), unicode_ci -> bin, second start = no dialog/no new backup, No path leaves DB untouched and the log still opens, backup-failure path (mysqldump removed from PATH) shows error and does not convert, Yes after that works, New QSO save with U+20BB7 stored as F0A0AEB7, ADIF `_INTL` import with emoji (F09F9880) / U+20BB7 / Müller OK. Not tested: real MariaDB 11.8, TCP/TLS dump, old app versions reading converted DBs, new-log creation via GUI (only code/grep), Filter/Search regression.
Behaviour change: cqrlog001 / cqrlog_common that were `*_general_ci`/`*_unicode_ci` become case/accent-SENSITIVE (same as the other per-log DBs always were).
Follow-up build 30 `(143)zf` (user's MariaDB 11.8.6, skip_name_resolve=1, account only `cqrlog@localhost`, dialog host `localhost`): backup failed with 1130 because mysqldump goes TCP/127.0.0.1 when `--host=localhost` is combined with `--port`; fix = `--protocol=socket` for host `localhost`, no `--port`. Reproduced in sandbox with `skip-name-resolve` in /etc/mysql/mariadb.conf.d/99-skipname.cnf + dropping `cqrlog@127.0.0.1` (restore both afterwards); `mysql -hlocalhost -P3306` shows `localhost:<port>` in processlist = TCP.
Follow-up build 31 `(143)zg` (MERGED, PR #35): a failed/incomplete backup file is deleted (call site in EnsureUtf8mb4). Tested with a fake failing `mysqldump` in a PATH dir of symlinks (empty PATH crashes the app).
User's real machine (aarch64, MariaDB 11.8.6) verified 2026-10-21 after build 30/31: cqrlog_common (9 tables, 0.2 s) and cqrlog001 (21 tables, 0.4 s) converted to utf8mb4_bin with backups (297 KB / 3.9 MB in ~/.config/cqrlog/utf8mb4_backup/); cqrlog002..015 stay utf8mb3_bin until each log is opened (004-006 have 20 tables = still old schema, upgrade adds the 21st as utf8mb4_bin); schema `cqrlog` (utf8mb4_unicode_ci) is not an app log, never touched. Nothing pending; remaining untested: emoji/U+20BB7 save on the real machine, other logs' conversion.
Lessons: the confirm dialog MUST run before `FreeAndNil(cqrini)` in OpenDatabase (MessageBox runs the event loop; timers of other forms touched the freed cqrini -> access violation). `dmUtils.IsFileThere` only does FileExists (no PATH search). Starting the app with an empty PATH crashes in unrelated startup code (EProcess "empty command-line"), so test the no-mysqldump case with a PATH of symlinks minus mysqldump. xdotool needs `LANG=C.UTF-8` to type non-ASCII; the mysql CLI shows `?` for utf8mb4 unless `--default-character-set=utf8mb4` (use hex()).

## Compiler optimisation study (2026-10-20): closed, keep `-O2`

`cqrlog.lpi` builds with `-O2 -Cg -Xs` (OptimizationLevel 2, no debug info, no CPU-specific flags). Measured, same sources, 3 interleaved runs each: `-O3` is NOT faster (ADIF import of 20k QSOs: CPU 8.45 s -> 8.71 s = +3%; DXCC modern engine full 11863 -> 12119 ms = +2%; 92 instead of 34 warnings; binary -0.7%). x86-64 `-CpCOREAVX2 -OpCOREAVX2 -CfAVX2` on the DXCC bench: ~2% (inside the ~5% noise) and the binary would not run on non-AVX2 CPUs. User machine is aarch64 (orangepi5pro): FPC 3.2.2 aarch64 only knows `cpu_armv8`/`fpu_vfp`, so there is nothing to tune. Decision: no `-O3`, no CPU-specific flags. Real speedups would have to come from code (e.g. ADIF import re-copies the remaining line per tag; fewer DXCC lookups). The AVX2 whole-app test was skipped (Xvfb/MariaDB died mid-run).
Re-verified 2026-10-21 against the FPC 3.2.2 compiler sources (/usr/share/fpcsrc/3.2.2/compiler; Gemini's "ARM optimisation" advice was checked): aarch64 `cpuinfo.pas` has ONLY `cpu_armv8` (already the default, `globals.pas:517`; used just for the gas `-march` string) and ONLY `fpu_vfp` (always hardware FP) -> `-Cp/-Op/-Cf` cannot tune anything on aarch64. `-CpARMV7A/-OpARMV7A/-CfVFPV3/VFPV4` etc. exist only for 32-bit ARM (arm/cpuinfo.pas, armv3..armv7em; no ARMV8 there). `-O3` = `-O2` + constant_propagate/nodedfa/loopunroll (globtype.pas:430) and measured no faster; `-O4` adds dead_values/fastmath/reorder_fields ("uncertain", avoid). `-Xs`/smart linking only shrink the binary. Do not re-open unless FPC is upgraded (3.3.x may add aarch64 CPU types); users can check with `fpc -i`/`-ic`/`-if`.
How it was measured (reusable): `dxcc-parser/tools/bench` (copy the dir to /tmp/bench/repo/src/dxcc-parser, plus `ctyfiles/`, `znacmech.pas`, `odbec.pas`; `tools/mkdxccdata.sh`; `fpc -dnuse_ddata -O2 ... tools/bench.lpr`); app-level = ADIF import of a generated 20k-record file with "No Check For Duplicates" + "more than 10 000 QSO" ticked, CPU from `/proc/<pid>/stat` utime+stime (import takes ~13 s; rows are visible in the DB only after the final commit).

## Upstream (OH1KH/CqrlogImproved devel) sync status (closed out 2026-09-29)

Fork last fully synced to upstream `ad8b830`; since then applied (merged as PR #27, build 24, `(143)z`): `39dfc36`, `3af21da`, `9fbb319`, `d16bc02` (JTTY mode), `03bfadd` (dData drop-view part only; dUtils Nick gating already in fork, lfm window position skipped) and ONLY the JTTY branch of `9c08860` (`if (DiffCalls > 2) or (WsjtxMode='JTTY')` in fNewQSO.pas). Already in fork: `956b859 3a2edff 18830cc 6898b04 49eb48a`, dData part of `2becfb4`. Nothing to take from `fc2a1b7 3664c62`.
Decided 2026-09-29 by the user: SKIP `9ffde7c` (callbook UTF-8), `2becfb4` remainder (fMain layout) and `0a0c6e6` (-r startup refactor); also skip `9c08860` remainder (74 debug-substitution lines + raw UDP hex dump: user rule = no debug-code updates if they slow execution). Do not re-propose these unless upstream changes them again or the user asks. Next sync: only look at upstream commits newer than `9c08860` (2026-09-26).
Upstream changelog numbers "(145)", fork uses "(143)". Re-fetch: `git remote add upstream https://github.com/OH1KH/CqrlogImproved.git && git fetch upstream devel`.
Headless WSJT-UDP test: /tmp scripts were throwaway; method = send QDataStream Status (type 1) packets to 127.0.0.1:2237 after File > Remote mode for wsjt; count packets until Call field fills (FT8 = 4, JTTY = 1 after this change).

## Upstream sync round 2 (applied and MERGED 2026-10-18 as PR #29 = `6a00d7c`, build 25, `(143)za`; upstream head seen: `c9410b8` 2026-10-16)

Applied: `e573ee6` (dUtils + help only; mode files move to `~/.config/cqrlog/mode_files`, verified migration keeps customised content), `0d41ac5` (Group edit repeatable + fMain refresh clears status panel; verified two consecutive group edits without reopening), `c9410b8` dData part only (verified: total distance 9359 km vs 28077 km before with 1 valid + 3 bad-locator QSOs).
Skipped by decision: `cd91f66` (QSO-list Profile/Distance menu rework, conflicts with fork fMain rework), `167e819` (PDF), `e573ee6` fNewQSO hunk (WSJT debug only), `c9410b8` fMain/help hunks (fork already restructured; help depends on `cd91f66`). Round 3 (2026-10-19, build 26, `(143)zb`): only `278dd79` (WS Suite contest exchange: `Pos('WS',RemoteName)=1`, one line applied by hand because upstream context uses `wsjtdebug`; no GUI test, truth-table checked). Round 4 (2026-10-19, build 27, `(143)zc`): `dca4c14` (callbook DB update UTF-8: UTF8copy instead of byte copy; applied cleanly, but the SQL `Writeln` debug gate was kept per the no-ungated-debug rule; build only, no callbook/QRZ test). Next sync: only look at upstream commits newer than `dca4c14` (2026-10-19); nothing pending. User-facing note given: first start moves the 4 mode-conversion files into `~/.config/cqrlog/mode_files/` (advise a backup of `~/.config/cqrlog`).
Test tip: per-log config lives in DB table `cqrlog_config` (column `config_file`) and overwrites `~/.config/cqrlog/1cqrlog.cfg` at log open - edit the DB row (not the file) to change settings headlessly, and set `[Station] Call` to avoid the "New empty log" notice.

## Workflow conventions (user-established; follow unless told otherwise)

- Branch: develop only on `claude/cqrlog-improved-devel-sync-3jikux`. Flow: implement -> `lazbuild --ws=qt6 -B cqrlog.lpi` (expect 0 errors, 34 warnings) -> verify under Xvfb where feasible -> bump `cBUILD`/`cBUILD_DATE` in `src/uVersion.pas` + add a `src/changelog.html` entry (fork numbering `(143)x`, newest on top) -> commit -> push.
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

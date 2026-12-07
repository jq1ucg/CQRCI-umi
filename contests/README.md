# CQRLOG contest definition files (format version 1)

Files in `<CQRLOG config dir>/contests/` (`~/.config/cqrlog/contests/`) define how the Status of a contest is tallied.
This README is the reference: `uContestRule.pas` (CQRLOG) and `tools/contest-def-editor.html` follow it, and
`tests.json` (shipped here) must give the same answers in both.

* One `*.ini` file per contest. UTF-8 without BOM, LF line ends (a BOM and CRLF are tolerated when reading).
* Sample files are written when they are missing (`jarl-allja.ini`, `jarl-fieldday.ini`, `jarl-6manddown.ini`,
  `jarl-acag.ini`, `jarl_pref.txt`). A file that exists is never overwritten.
* New / changed / removed files are picked up within a few seconds (no restart). A file with an error is skipped and
  listed in *Window > Contest definitions* (file, line, reason); the program never stops because of a bad file.
* Lines: `[Section]`, `Key=Value`. Blank lines and lines starting with `;` or `#` are ignored. A comment may also
  follow a value after a space and `;` (`Priority=10 ; comment`). Section and key names are case-insensitive.

## [Contest]
| Key | |
|---|---|
| `Name` | display name (required) |
| `Match` | regular expression (subset below), tested case-insensitively as a partial match against the contest name typed in the Contest window (required) |
| `Priority` | integer, default 0. When several files match, the largest wins |

## [Bands]
`List=160M/1.9M,80M/3.5M,...` comma list. `40M` is the band name stored in the log (`cqrlog_main.band`, exact match), the
optional text after `/` is the label shown in the Status (default: the band name). The list order is the Status order.
QSOs on other bands are not counted.

## [Mults]
| Key | |
|---|---|
| `Source` | log field that holds the multiplier text. One of: `srx_string` (default) `srx` `stx_string` `stx` `state` `qth` `remarks` `loc` `iota` `county` |
| `Normalize` | comma list applied to the value before `Extract`: `nospace` (remove blanks), `upper` (A-Z to upper case, other characters unchanged) |
| `Extract` | regular expression (required). The first capture group is the multiplier code. No match / empty group = no multiplier |
| `Scope` | `band` (default: a code counts once per band, mults = sum over bands), `bandmode` (once per band and mode), `total` (once in the whole contest) |
| `Codes` | valid codes. `@file.txt` (same folder; one code per line, `#` comment, text after a `,` is ignored), `a,b,c` inline, or `db:JCC,JCG,AJA` (JARL master list in the CQRLOG database). Empty = every extracted value counts |
| `Order` | order of the codes in the Status: `file` (order of `Codes`; without a list = `asc`) or `asc` (plain byte order of the text: `10 < 101 < 11`) |

A code that is not in `Codes` is not counted as a multiplier (the QSO still counts). The code text is compared exactly
(case sensitive, after `Normalize`).

## [Points]
`Default=1` points per QSO. `Mode.CW=2`, `Mode.SSB=1` ... points of a QSO by mode (mode in upper case), `Band.2M=2` points by band (band name as in the log).
QSOs saved with a `/Dupe` mark (Contest window "Mark dupe") are not counted at all; `DUPES` is their number.

Points rules (since build 129 `2g`; additive, old files are unchanged): `Rule.N.*` with N = 1..999 (evaluated in the order of N).

| Key | |
|---|---|
| `Rule.N.Code` | comma list of multiplier codes (the code found by `Extract` and accepted by `Codes`; exact, case sensitive) |
| `Rule.N.Value` | regular expression (subset below, "found anywhere") on the value of `Source` after `Normalize` |
| `Rule.N.Mode` | comma list of modes (`CW,SSB`, upper case) |
| `Rule.N.Band` | comma list of bands (`40M,2M`) |
| `Rule.N.Points` | integer (required). `5` **sets** the points of the QSO, `+1` **adds** to them |

All conditions given in a rule must match; at least one condition is required. Evaluation for one QSO: `Default`, replaced by `Band.x`, replaced by `Mode.x`
(the mode wins over the band); then the **first** matching rule with a plain number sets the points; then **every** matching `+n` rule is added.
A rule that uses `Mode` makes the Status ask the database for the mode too (like `Mode.x`).
Example (points 5 for the sections of the own area, 2 for any other number, +1 for exchange 77):
```
[Points]
Default=1
Rule.1.Code=101,102,103
Rule.1.Points=5
Rule.2.Value=^\d+$
Rule.2.Points=2
Rule.3.Value=^77$
Rule.3.Points=+1
```

## [Score]
`Formula=QSOPOINTS*MULTS`. Only numbers (`12`, `1.5`), `+ - * /`, unary minus, parentheses and the variables
`QSO` (QSOs), `QSOPOINTS` (sum of points), `MULTS` (multipliers by Scope), `DUPES`. Division by zero gives 0. Anything else is an error.

## [Display]
| Key | |
|---|---|
| `Type` | `flat` (default), `hierarchy`, `matrix`, `none`: kind of the multiplier table (see layout files, phase 2b) |
| `Layout` | layout file (`*.layout.json`) in the same folder |
| `Header` | first line of the Status (optional) |
| `Line` | one line per band that has QSOs |
| `Separator` | line before the totals (optional) |
| `Total`, `Total2` | total lines (`Total2` optional) |

Templates: `{name}` or `{name:width}` (width &gt; 0 right aligned, &lt; 0 left aligned, in characters; an unknown name is left as typed).
`Line`: `{band}` `{label}` `{qso}` `{points}` `{mult}` `{codes}` (comma separated). `Total`: `{qso}` `{points}` `{mult}` `{multtotal}`
(number of valid codes, or of different codes found when there is no list) `{score}` `{dupes}`.
Numbers: an integer is written without decimals, otherwise at most 2 decimals.

## Regular expression subset
`^ $ . \d \D \s \S \w \W [..] [^..] ( ) (?: ) | ? * + {n} {n,} {n,m}` and escaped punctuation (`\. \- \/ \\`).
Not allowed (error): lookaround `(?=` `(?!` `(?<`, named groups, flags `(?i)`, back references `\1`, `\b \B \p{..}`, POSIX classes,
lazy / possessive quantifiers (`*?` `+?` `{n,m}?` `*+`). `Extract` needs at least one capture group.
Matching is "found anywhere" (use `^` and `$` to anchor), leftmost, greedy with backtracking (Perl / JavaScript behaviour).

## Examples
`jarl-allja.ini` (63 prefecture codes: `101`-`114` and `02`-`50`, `Extract=^(?:599|59)?(\d{2,3})[A-Za-z]?$` after `nospace`)
and the other samples in this folder.

## Importing N1MM+ user defined contests
`tools/contest-def-editor.html` > **Import UDC…** converts N1MM+ `*.udc` files (and the `*.sec` section list named by `MultWindowType`, matched with the
`Type=` of its first line) into an `*.ini` plus a code list `<Type>.txt`. UDC / SEC files are read as UTF-8 (Shift_JIS as a fallback).
Sources: the Japanese domestic set https://github.com/JI1FLB/N1MM-Japanese-Domestic-UDC (MIT) and the N1MM+ download list
https://n1mmwp.hamdocs.com/mmfiles/categories/userdefinedcontests/ (may need a login). Format reference: https://n1mmwp.hamdocs.com/appendices/udc-editor/

| UDC | INI |
|---|---|
| `Name` / `DisplayName` | `Name` (DisplayName, else Name), `Match=^Name$` |
| `Multiplier1Name` / `MultSqlString` = Sect / Section | `Source=srx_string`, `Extract=^(.+)$`, `Normalize=nospace,upper` (no `upper` if the list has lower case), `Codes=@<Type>.txt`, `Order=file` |
| = Misc / Exchange | `srx_string`, no code list; Comment = `remarks`; Grid / SGrid = `loc` (4 / 6 characters); CQZONE / ZN = `srx_string`, `^(\d{1,2})$` |
| other multipliers (country, WPX, continent ...) | not convertible: `Formula=QSOPOINTS`, warning |
| `IsMultPer` / `IsMult1Per` | 1 = `band`, 3 = `bandmode`, 2 = `bandmode` (warning), 4 = `total`; empty / 0 = `band` (warning) |
| `MultiplierBands` | 1 = 160-10 m (contest bands), 2 = + 30/17/12 m, 3 = 1 + 6 m, 2 m, 4 = 6 m ... 3 cm; bands named in `PointsPerContact` are added |
| `PointsPerContact` / `BonusPoints` | plain number = `Default`; `SSB, 1, CW, 2` = `Mode.SSB`, `Mode.CW` (USB/LSB = SSB); `160m, 1, 2m, 2` = `Band.160M`, `Band.2M`; `SectIs_x, n` = `Rule.N.Code` (grouped by points); `ExchIs_x, n` / `+n` = `Rule.N.Value=^(?:x\|y)$`; `ExchIsNum` / `ExchIsNotNum` = `Value=^\d+$` / `\D`; `ExchIs_Empty` = `Value=^$`. Not converted (warning): continent, country, `/QRP`, callsign bonus, `SameContinent` ... (a condition that gives the default points is not reported) |
| `NumMults=0`, `MultMult=0` | `Formula=QSOPOINTS`; otherwise `QSOPOINTS*MULTS` |
| `BonusPoints*`, `PointsMultBy*`, `PowerMult`, `CountMultOnlyFor*`, second / third multiplier | not converted (warning) |
| `DupeType`, `DupeSqlString`, Cabrillo, entry window, sessions, band change limits | ignored (not part of a tally) |

Checked with the 51 UDC / 50 SEC files of the Japanese domestic set: all convert, all 49 resulting rule files load in CQRLOG's `uContestRule`, and the points of
49 files x bands x 5 modes x ~47 values are identical in `uContestRule` and in the editor (JavaScript). Only 3 files keep something that is not converted (a callsign bonus, `/QRP`, ...).

## tests.json
Test vectors for `Extract`, the regex subset, `Formula`, `{template}` formatting and a whole tally. CQRLOG's
`tools/contest-rule-tests/crtests.pas` and `tools/contest-def-editor.html` ("Self test" button) must pass all of them.

## Layout files (`*.layout.json`)
Referenced by `[Display] Layout=` (same folder). Edited with `tools/multi-layout-editor.html`. Read again when the file changes
(no restart). A missing/broken file = built-in defaults (problems are listed in "Contest definitions"). Unknown keys are reported and ignored.
Colours are `"#RRGGBB"`.

| Key | Meaning |
|---|---|
| `version` | must be `1` |
| `type` | `flat` (Area/Band tabs), `hierarchy`, `matrix` |
| `cell.mark` | mark for a worked cell (max 2 chars), `cell.bgGot` / `cell.colorGot`, `cell.bgNone` / `cell.colorNone` |
| `header.bg` / `header.fg` / `header.groupBg` | header and group row colours |
| `header.format` | Band tab column header: `{band}` `{mult}` (codes worked on the band) `{multtotal}` (codes in the table), `\n` = new line; default = band name |
| `rows.blocks` | Area tab: areas side by side, 1..6 (default 4) |
| `rows.groups` | `[{"title":"北海道","codes":"101-114,02"}]` own groups instead of the CSV's area column (numbers, ranges, text codes; order = file order; codes in no group keep the CSV area) |
| `columns.bands` | Band tab: `auto` = bands with QSOs (default), `all` = every known band |
| `columns.width` | Band tab: band column width 24..200 (default 48) |
| `columns.split` | `none` / `mode`: accepted, not applied yet (the CSV has no mode) |
| `codeColumn` | `{bg, align}`: colour (omit = as other cells) and `left` / `right` of the code column |
| `totals.show` | Band tab: last row with the worked count per band |
| `cell.recentMinutes` / `cell.bgRecent` | accepted, not applied yet (the CSV has no time) |
| `font.size` | 0 = window font, else 6..32 |
| `acag.worked` / `acag.missing` | `{bg, fg}` of the Worked / Missing pills |
| `acag.selected` | selected row colour |
| `acag.workedOnly` / `acag.missingOnly` | start state of the filters (true/false) |
| `acag.initial` | `{area, pref}` initial selection (0..) |
| `acag.benchmark` | `{scale, workedPercent, iterations}` for `tools/acag-bench` |
| `comment` | free text |

The city/gun/ku column count is fixed (3 groups x 2 columns). Mode split and the recent highlight are accepted but not applied yet. Unlisted keys of the mock `rows.order` / `header.lines` are accepted and ignored.

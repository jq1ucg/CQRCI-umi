# CQRCI Development / Verification Environment

Reproducible setup for building and smoke-testing CQRCI (GTK2 and QT6
widgetsets) and for validating database migration SQL, on a fresh Ubuntu
24.04 (Noble) host. Every step below was actually run and verified working
in a real session on 2026-08-19.

Run everything as root (or prefix with `sudo`).

**QT6 is the required target for routine verification/builds going forward
— skip §1 (GTK2) unless a change specifically needs GTK2-only validation.**
Jump straight to §2.

## 1. GTK2 build (optional — not needed for routine verification)

### 1.1 Install the FPC/Lazarus toolchain

```bash
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  git lazarus-ide lcl lcl-gtk2 lcl-nogui lcl-units lcl-utils lazarus \
  lazarus-src fp-units-misc fp-units-rtl fp-utils fpc fpc-source libssl-dev
```

Do **not** add `lazarus-doc` — it pulls in `libgraphviz-dev` → `libgd-dev`,
and on hosts that also have the `ondrej/php` PPA configured, apt prefers a
newer `libgd-dev` from that PPA which this session's network proxy blocks
(`Invalid response from proxy: 403`). If you hit that:

```bash
DEBIAN_FRONTEND=noninteractive apt-get install -y --allow-downgrades \
  libgd3=2.3.3-9ubuntu5 libgd-dev=2.3.3-9ubuntu5
```

(pins both packages to the plain Ubuntu archive build instead of the PPA
one), then re-run the install above.

### 1.2 Verify the toolchain

```bash
fpc -version      # Free Pascal Compiler version 3.2.2+dfsg-32 ...
lazbuild --version # 3.0
```

### 1.3 Build

```bash
cd /path/to/CQRCI
rm -rf src/*.o src/*.ppu src/*.lrs src/*.compiled
mkdir -p /tmp/lazarus-pcp
lazbuild --ws=gtk2 --pcp=/tmp/lazarus-pcp src/cqrlog.lpi
```

Expect exit code 0, a `src/cqrlog` binary (~65MB, stripped ELF64), and a
summary line like `(1008) 181558 lines compiled` / `(1021) NN warning(s)
issued`. The very first line of output —
`Error: File "../images/world_borders.png" not found.` — is a benign
resource-lookup message from lazbuild's resource compiler, not a build
failure; ignore it as long as the exit code is 0 and the binary exists.

## 2. QT6 build (required target — do this one)

Ubuntu 24.04's own repos only ship `lcl-qt5` — there is no `lcl-qt6` /
`libqt6pas` package. The Lazarus **source** for the qt6 LCL interface is
present once `lazarus-src` is installed (see §1.1) at
`/usr/lib/lazarus/3.0/lcl/interfaces/qt6`; what's missing is the compiled
Pascal↔Qt6 bridge library, `libQt6Pas`.

### 2.1 Install libQt6Pas from upstream release binaries

Use the prebuilt `.deb` from the upstream project
(https://github.com/davidbannon/libqt6pas/releases) rather than building
libQt6Pas from source:

```bash
curl -sSL -o /tmp/libqt6pas6.deb \
  "https://github.com/davidbannon/libqt6pas/releases/download/v6.2.10/libqt6pas6_6.2.10-1_amd64.deb"
apt-get install -y /tmp/libqt6pas6.deb
```

This pulls in the real Qt6 runtime libraries (`libqt6core6`, `libqt6gui6`,
`libqt6widgets6`, `libqt6printsupport6`, `qt6-qpa-plugins`, ...) as
dependencies automatically — no separate Qt6 install step needed.

Check for a newer release tag at the URL above if `v6.2.10` is no longer
current; the asset filename pattern is
`libqt6pas6_<version>-1_amd64.deb`.

### 2.2 Add the missing dev symlink

The package only ships versioned `.so` files (`libQt6Pas.so.6`,
`libQt6Pas.so.6.2.10`); FPC's linker looks for the unversioned
`libQt6Pas.so` at link time (`-lQt6Pas`), which the package doesn't
provide:

```bash
ln -sf /lib/x86_64-linux-gnu/libQt6Pas.so.6 /lib/x86_64-linux-gnu/libQt6Pas.so
ldconfig
```

### 2.3 Build

```bash
cd /path/to/CQRCI
rm -rf src/*.o src/*.ppu src/*.lrs src/*.compiled
mkdir -p /tmp/lazarus-pcp-qt6
lazbuild --ws=qt6 --pcp=/tmp/lazarus-pcp-qt6 src/cqrlog.lpi
```

Same success criteria as §1.3. `ldd src/cqrlog | grep "not found"` should
print nothing.

## 3. Runtime smoke test (headless, via Xvfb)

Works the same for either widgetset's binary.

```bash
apt-get install -y xvfb
Xvfb :99 -screen 0 1280x1024x24 &
export DISPLAY=:99

cd /path/to/CQRCI/src
timeout 15 ./cqrlog > /tmp/cqrlog_run.log 2>&1 &
sleep 8
ps aux | grep -i "[c]qrlog"     # process should still be alive, not exited
cat /tmp/cqrlog_run.log         # look for the version banner, no SIGSEGV/crash trace
```

On first run (no `~/.config/cqrlog` yet) the app shows a native dialog
about a missing `ctyfiles/Country.tab` config file — that's expected
first-run behaviour, not a crash. A real screenshot can be captured with
`import -window root /tmp/screenshot.png` (from `imagemagick`, `apt-get
install -y imagemagick` if needed).

## 3a. DXCluster/RBN spot-burst load testing (mock telnet server)

`tools/mock_telnet_spots.py` is a small standalone script (stdlib only, no
deps) that listens on a local TCP port and, once cqrlog connects, floods it
with synthetic RBN-skimmer-style spot lines as fast as possible for a
configurable duration. It exists to reproduce timing-sensitive bugs in the
telnet receive path (e.g. races between the DXCluster worker thread and the
main thread) that only show up under a heavy, sustained burst of spots —
the kind seen during contests or big FT8 openings — without needing any
real network access to RBN/a DX cluster.

```bash
python3 tools/mock_telnet_spots.py 17300 --duration 180
```

Point cqrlog at it instead of a real server, in the running log's
`~/.config/cqrlog/<N>cqrlog.cfg`:

```ini
[DXCluster]
Addr=127.0.0.1
Port=17300
Desc=LocalLoadTest
ConAfterRun=1

[Skimmer]
QSLEnable=1
```

Then, under Xvfb (see §3), open **Window > DXCluster** and click **Connect**.

Caveats found while building this:
- The `[Window]` section (`DXCluster=1` etc.) does **not** auto-open the
  window on startup — it's only ever written, never read, by this codebase.
  The window must be opened via the menu (or driven with `xdotool`) every run.
- `lTelnet.Connected` (and the button flipping to "Disconnect") can read as
  true before the OS-level TCP handshake has actually completed, since the
  underlying connect is non-blocking. Don't trust the UI state alone —
  confirm a real connection with `ss -tnp | grep <port>` and check that the
  mock server's own log actually printed `connection from ...` (make sure
  its stdout isn't redirected to a file without `python3 -u` /
  `stdbuf -oL`, or you'll be staring at a buffered-empty log).
- `AutoOpen=1` in `cqrlog_login.cfg`'s `[Login]` section is needed for the
  app to open the last log unattended on startup; without it you'll be
  stuck at the log-selection screen in a headless run.

## 4. DB migration SQL verification (real MariaDB)

Use this whenever a schema/migration change (`dData.pas`
`UpgradeMainDatabase` / `dData.lfm` `CREATE TABLE` / `CREATE VIEW`
scripts) needs validating against a real server rather than just eyeballed.

```bash
apt-get update
apt-get install -y mariadb-server
mkdir -p /var/run/mysqld && chown mysql:mysql /var/run/mysqld
mysqld_safe &          # no systemd in a plain container; adjust if systemd is available
```

Then, in a scratch database:
1. Create a minimal schema covering just the columns/tables the change
   touches (doesn't need to be the full ~50-column `cqrlog_main` — just
   enough for the `ALTER TABLE` / `CREATE VIEW` statements under test to
   resolve).
2. Run the exact SQL strings copy-pasted from `src/dData.pas` /
   `src/dData.lfm` — don't hand-retype them, copy verbatim so you're
   testing what actually ships.
3. Run destructive/idempotent statements (e.g. `ADD COLUMN IF NOT EXISTS`)
   twice to confirm they're safe to re-run.
4. `DROP DATABASE` the scratch DB when done; leave `mariadb`/`mysqld_safe`
   running for next time.

## 5. Notes on this repo's large-file / LFS setup

`cqrlog-qt6-devenv.tgz` and (optionally, force-added) `src/cqrlog` are
tracked via `git lfs` rather than as plain blobs — see `.gitattributes`.
`.gitignore` at the repo root lists both the old `*.tgz` CI backups (no
longer tracked) and standard build artifacts (`src/*.o`, `src/*.ppu`,
`src/cqrlog`, etc.) — the latter is why `src/cqrlog` needs `git add -f` (or
LFS tracking) if you deliberately want to commit a prebuilt binary; a plain
`git add` won't pick it up.

If you clone this repo fresh and plan to use `cqrlog-qt6-devenv.tgz`, run
`git lfs install` once per machine before cloning/pulling so the LFS
pointer files resolve to their real content automatically.

## 6. Rig-poll CPU investigation (CQRLOG + WSJT-X sharing one rigctld)

Reported symptom: CQRLOG's CPU usage rises when WSJT-X is also running.
Investigated on real hardware (Orange Pi 5 Pro, Icom IC-7610 via
`rigctld -m 3078 -s 115200`, both CQRLOG and WSJT-X pointed at the same
`127.0.0.1:54532`), using `strace`, `lsof`, `ss`, `tcpdump`, and `pidstat`,
cross-checked against this source tree. Findings, so later sessions don't
have to re-derive them:

- **Not RBN-driven.** `fRbnMonitor.pas`'s `RIG`-keyword band/mode filter
  (`frmTRXControl.GetFreqkHz` / `GetActualMode`) only reads the already-cached
  `fFreq`/`fMode` fields in `uRigControl.pas` — it does not issue a new
  rigctld query per spot. RBN spot rate (verified ~5/s in practice) is not
  the driver.
- **Root cause: `uRigControl.pas`'s self-paced poll loop** (`tmrRigPoll` /
  `OnRigPollTimer`). Once a poll round's RPRT replies are all in, it re-arms
  at a fixed `fPollMinAdvanceMs` floor (independent of `fRigPoll`/the UI
  "Poll interval" field) rather than waiting for the next full tick — see
  the `【全体最適化①】` comments around line 950-985. With a fast CAT link
  this keeps the loop cycling continuously at roughly that floor. Adding a
  second concurrent rigctld client (WSJT-X) increases contention on the one
  physical CAT link rigctld serializes, which — per this same code's own
  `RPRT`-handling comments — can cause a single logical poll-round reply to
  arrive split across more `recv()` calls, inflating per-round syscall /
  eventfd / GUI-redraw overhead even without the round *rate* necessarily
  rising.
- **Dead ends confirmed empirically, not just in theory:**
  - Enabling "Simple rig" (`chkSimpleRig`) — which skips `\dump_caps` and
    shrinks each poll round to just `+f +m` — measured **no meaningful CPU
    change** (`htop`, ~11-12% before and after). Expected in hindsight: it
    reduces payload per round, not round *frequency*, and the per-round
    fixed overhead (syscalls, GUI update) dominates.
  - Raising the UI "Poll interval" (`edtPoll`, ini key `poll`, →
    `TRigControl.RigPoll`/`fRigPoll`) does **not** slow the steady-state CAT
    round rate, because the fast-advance logic above overrides it whenever
    the rig responds promptly. `fRigPoll` still matters for other things
    (see below) — just not for this.
  - `pidstat` before/after toggling WSJT-X, taken as three separate
    steady-state snapshots (off / on / off again), showed **no significant
    difference** (9.90% / 8.59% / 8.50% avg CPU on an 8-core box) — the
    effect, if any, is smaller/more situational than the initial strace
    made it look, or is concentrated in transients (WSJT-X startup,
    active-TX bursts) rather than steady idle polling.
- **Why the "Poll interval" preference field still exists** despite the
  above: `fRigPoll`/`poll` is reused for several *other* things that do
  still depend on it directly: the response-timeout budget
  (`fPollTimeout` rounds × `fRigPoll`), the GUI refresh cadence
  (`fTRXControl.pas`'s `tmrRadio.Interval := radio.RigPoll`, i.e. how often
  `SynTRX` redraws the frequency/mode display), and even the mouse-wheel
  frequency-spinner debounce (`tmrChokeWheel`, same ini value reused for an
  unrelated purpose). It predates the fast-advance optimization and was
  presumably the *real* poll interval before that was added.
- **Fix applied (merged, PR #22):** raised `fPollMinAdvanceMs` from `80` to
  `200` (line ~279) to directly throttle the steady-state round-rate floor.
  Confirmed on real hardware that frequency/mode display tracking still
  feels responsive at 200ms. **Not yet re-confirmed with `pidstat` post-fix**
  — given the pre-fix pidstat runs above already showed no clear WSJT-X
  effect, re-measure before assuming this fully solved the original
  complaint, and don't be surprised if the win is modest.
- **Unexplored, not implemented:** splitting CQRLOG (USB CAT) and WSJT-X
  (IC-7610's built-in LAN/RS-BA1-protocol interface, e.g. via `wfview` on
  Linux) onto two independent physical control paths, so they stop sharing
  one `rigctld` entirely. Analysis only, not attempted — open questions:
  whether the IC-7610's firmware actually processes USB and LAN control
  concurrently (vs. serializing internally regardless), and the added
  setup/reliability cost of running `wfview` just for this. Treat as a
  fallback if the `fPollMinAdvanceMs` change proves insufficient, not a
  first move.

## 7. Headless QT6 GUI test environment (Xvfb + xdotool) — one-shot setup + gotchas

`tools/setup-qt6-headless-devenv.sh` automates everything in this section
(toolchain incl. building `libQt6Pas` from source, MariaDB user, Xvfb,
CQRLOG's own resource-file layout) in one run — verified working on a fresh
Ubuntu 24.04 container on 2026-09-23. Run it once per fresh container:

```bash
tools/setup-qt6-headless-devenv.sh /path/to/CQRCI
cd /path/to/CQRCI/src && lazbuild --ws=qt6 -B cqrlog.lpi
DISPLAY=:99 ./cqrlog --debug=1 -q
```

It builds `libQt6Pas` from the Lazarus-bundled cbindings source (via
`qt6-base-dev`'s `qmake6`) rather than §2's prebuilt-`.deb`-from-GitHub
approach — use whichever one your session's network proxy actually allows
(GitHub release downloads vs. the plain Ubuntu apt archive).

The rest of this section is hard-won process knowledge for driving the
running app with `xdotool`/`import` (ImageMagick) that a script can't
capture — read it before spending tool calls rediscovering the same things:

- **The Xvfb screen has a fixed size** (1400x900 above). A window moved so
  any part of it extends past that boundary silently eats clicks in the
  off-screen region — `xdotool mousemove --window <id> X Y click 1` still
  "succeeds" with no error, the click just never reaches the intended
  widget. Always `xdotool getwindowgeometry --shell <id>` right before
  computing click coordinates, and keep every window's `X+WIDTH`/`Y+HEIGHT`
  within the screen bounds.
- **There is no window manager.** Clicking on a window does *not* raise it.
  `xdotool windowraise <id>` immediately before interacting with that
  window is mandatory — and "immediately" is load-bearing: any intervening
  action on a *different* window (closing a popup, screenshotting another
  window, even just a `windowmove`) can silently change which window is
  topmost, so re-raise right before every click/type, not once per test.
  When a click/keypress seems to have no effect, the first thing to check
  is `xdotool search --name ""` for an unexpected extra window (see next
  point) sitting on top and eating the input, before suspecting the app.
- **Stray popups silently eat all further input until dismissed** — e.g. a
  small untitled/`cqrlog`-titled window like "CW interface: No keyer
  defined for current radio!" (triggered by Contest-window Call field
  exit/dupe-check macro logic when no CW keyer is configured) can appear
  between two xdotool commands with no visible warning in a screenshot
  taken before it appeared. After any interaction that didn't produce the
  expected on-screen change, re-run `xdotool search --name ""` and compare
  against the expected window list before assuming the feature is broken.
- **Contest window's own `Call` field (`fContest.pas`) is comparatively
  unreliable to drive via xdotool** — focus can jump to an unrelated field
  (e.g. `NR r`) or get intercepted by the popup above. **New QSO's own
  Call/Frequency/Mode/Contestname fields are reliable**, and driving a test
  through New QSO's fields + its own "Save QSO" button works fine without
  ever touching Contest's Call field, as long as Contest is `Showing`.
  One catch: some code checks `frmContest.cmbContestName.Text` specifically
  (e.g. the live "is a contest active" gate used when a spot arrives) while
  other code reads `frmNewQSO.edtContestName.Text` (what actually gets
  saved to the DB) — these are two independent fields that don't auto-sync
  unless driven through Contest's own Save button (which copies one into
  the other); set whichever one the code path you're testing actually
  reads, and set both if unsure.
- **`TColorMemo`-based widgets (Band Map, `uColorMemo.pas`) capture as a
  solid black rectangle via `import -window <id>`/`import -window root` if
  *any* part of that window — even just its toolbar row — is currently
  occluded by another undecorated window.** This is a real capture
  artifact of the no-compositor/no-backing-store setup, not a widget bug:
  the occluded region's server-side pixmap is stale/undefined. Always
  position windows with zero mutual overlap before screenshotting one
  (`xdotool windowmove`/`windowsize` to push others fully clear), and
  re-verify geometry — two windows both anchored near the same default
  spawn position is the usual cause.
- **Band Map's title changes to "BM PAUSED!" whenever it has been the
  active/focused window**, and while paused `SyncBandMap`/`SyncBandMapColors`
  no-op (`if BmPause then exit`), freezing the visible list — a real,
  intentional "don't jump the list while I'm reading/clicking it" feature,
  not a bug. Check `xdotool getwindowname <id>` for this title before
  concluding a data/logic change isn't taking visual effect; the window
  needs to lose focus (e.g. raise a different window) to resume updating.
- **First-run wizard** (`~/.config/cqrlog` doesn't exist yet): pick "local
  machine's SQL server" (not "your linux user folder", which tries to
  manage its own embedded MySQL instance, nor "external networked"); the
  default `cqrlog`/`cqrlog`/`localhost:3306` matches what the setup script
  above provisions. The wizard then tries to spawn an interactive terminal
  (`~/create_cqr_user.sh`) to create that MySQL user via `sudo` — which
  hangs forever with no terminal available headlessly. Since the script
  already created the user beforehand, unblock the wizard's polling loop
  directly instead of waiting for the terminal:
  ```bash
  echo 0 > /tmp/cqrSQLUsrCreate
  echo "Done!" > /tmp/cqrBashDone
  ```
- **Concurrent `Writeln` debug output from multiple threads** (main thread
  event handlers vs. `TBandMapThread`/RBN monitor thread) to the same
  redirected stdout log file **interleaves and truncates individual
  lines** under load — a debug line that looks suspiciously cut off
  mid-value is not proof of a real bug in the code being debugged, it's
  two threads' unsynchronized `write()` calls colliding. When precision
  matters (e.g. proving exactly what string got stored), write to a
  dedicated file with `AssignFile`/`Append`/`Writeln`/`CloseFile` around
  the single statement in question instead of trusting `Writeln` to
  stdout.

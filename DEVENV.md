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

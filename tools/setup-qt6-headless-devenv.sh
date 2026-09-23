#!/bin/bash
# Reproducible one-shot setup for the QT6 headless build+GUI-test environment
# used to verify CQRCI changes under Xvfb (build the binary, run it, drive it
# with xdotool, screenshot with ImageMagick). Verified working on a fresh
# Ubuntu 24.04 (Noble) container on 2026-09-23.
#
# This complements DEVENV.md's own §2 (QT6 build via the davidbannon/libqt6pas
# prebuilt .deb from GitHub releases): that approach needs github.com release
# downloads to be reachable, which some sandboxed sessions' network proxies
# block. This script instead builds libQt6Pas FROM SOURCE using the
# Lazarus-bundled C++ bindings plus Ubuntu's own qt6-base-dev — no external
# downloads beyond the Ubuntu apt archive. Use whichever approach's network
# path actually works in your environment.
#
# Run as root (or prefix each command with sudo). Idempotent: safe to re-run.
#
# Usage: tools/setup-qt6-headless-devenv.sh [path-to-repo-checkout]
# (defaults to the directory this script lives two levels above)

set -euo pipefail

REPO_DIR="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
echo "Using repo checkout: $REPO_DIR"

echo "== 1. Toolchain + GUI test tools (fpc, lazarus, qt6-base-dev, xdotool, imagemagick, mariadb) =="
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y \
  fpc lazarus qt6-base-dev qt6-base-dev-tools \
  libqt5pas1 libqt5pas-dev \
  xvfb xdotool imagemagick \
  mariadb-server mariadb-client

echo "== 2. Build libQt6Pas from the Lazarus-bundled cbindings source =="
# Ubuntu ships lazarus-src's qt6 LCL interface source but no compiled
# libQt6Pas.so; qt6-base-dev supplies qmake6 + the Qt6 headers/libs needed to
# build it. This installs libQt6Pas.so(.6[.x]) into /usr/lib/x86_64-linux-gnu
# and refreshes the linker cache, so lazbuild --ws=qt6 can link against it.
QT6PAS_SRC="/usr/lib/lazarus/3.0/lcl/interfaces/qt6/cbindings"
if [ -d "$QT6PAS_SRC" ]; then
  (
    cd "$QT6PAS_SRC"
    qmake6 Qt6Pas.pro
    make -j"$(nproc)"
    make install
  )
  ldconfig
  ldconfig -p | grep -i qt6pas || { echo "libQt6Pas not found after install" >&2; exit 1; }
else
  echo "warning: $QT6PAS_SRC not found (unexpected lazarus-src layout) - skipping libQt6Pas build" >&2
fi

echo "== 3. MariaDB: start service + create the 'cqrlog'/'cqrlog' user CQRLOG's first-run wizard expects =="
service mariadb start
sleep 2
mysql -e "
  CREATE USER IF NOT EXISTS 'cqrlog'@'localhost' IDENTIFIED BY 'cqrlog';
  GRANT ALL PRIVILEGES ON *.* TO 'cqrlog'@'localhost' WITH GRANT OPTION;
  CREATE USER IF NOT EXISTS 'cqrlog'@'127.0.0.1' IDENTIFIED BY 'cqrlog';
  GRANT ALL PRIVILEGES ON *.* TO 'cqrlog'@'127.0.0.1' WITH GRANT OPTION;
  FLUSH PRIVILEGES;
"

echo "== 4. Xvfb (:99, 1400x900) =="
rm -f /tmp/.X99-lock
Xvfb :99 -screen 0 1400x900x24 >/tmp/xvfb.log 2>&1 &
disown
sleep 2
DISPLAY=:99 xdotool getdisplaygeometry

echo "== 5. Resource files CQRLOG's own first run needs to find (ctyfiles etc.) =="
# CQRLOG looks for ctyfiles/help/etc. both in <binary_dir>/share/cqrlog/ AND
# in ~/.config/cqrlog/ctyfiles/ -- neither exists yet on a fresh checkout;
# without this you'll hit "Unable to open file .../ctyfiles/Country.tab" on
# first launch. This mirrors what `make install` would normally lay down.
SHARE_DIR="$REPO_DIR/share/cqrlog"
mkdir -p "$SHARE_DIR"
for d in ctyfiles help members xplanet zipcodes images; do
  [ -d "$REPO_DIR/$d" ] && cp -r "$REPO_DIR/$d" "$SHARE_DIR/"
done
[ -f "$REPO_DIR/src/changelog.html" ] && cp "$REPO_DIR/src/changelog.html" "$SHARE_DIR/"
mkdir -p /root/.config/cqrlog
[ -d "$REPO_DIR/ctyfiles" ] && cp -r "$REPO_DIR/ctyfiles" /root/.config/cqrlog/

echo "== Done =="
echo "Build with:   cd $REPO_DIR/src && lazbuild --ws=qt6 -B cqrlog.lpi"
echo "Run with:     DISPLAY=:99 $REPO_DIR/src/cqrlog --debug=1 -q"
echo "See DEVENV.md section 7 for the first-run wizard walkthrough and"
echo "xdotool/screenshot gotchas discovered while GUI-testing under this setup."

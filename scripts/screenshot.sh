#!/usr/bin/env bash
# Build Runa, launch it and capture the main window.
#   scripts/screenshot.sh <name> [extra app arguments…]
#   RUNA_SKIP_BUILD=1 scripts/screenshot.sh …   # without building first
# Output: docs/screenshots/<name>.png (not in git)
# RUNA_SUPPORT_DIRECTORY: a folder for Runa's data, so that a test does not touch your own library.
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="${1:?usage: scripts/screenshot.sh <name> [app args…]}"
shift || true
DERIVED="${RUNA_DERIVED_DATA:-$PWD/.build/DerivedData}"
APP="$DERIVED/Build/Products/Debug/Runa.app"

# RUNA_SKIP_BUILD=1: reuse the last build (several captures in a row build once).
if [ "${RUNA_SKIP_BUILD:-0}" != "1" ]; then
  xcodebuild -project Runa.xcodeproj -scheme Runa -destination 'platform=macOS' \
    -derivedDataPath "$DERIVED" -skipPackagePluginValidation build CODE_SIGNING_ALLOWED=NO -quiet 2>&1 | grep -v appintents || true
fi

# Compile the window lookup once (running `swift script.swift` in a loop is slow and CPU heavy).
WINDOW_ID_TOOL=".build/window-id"
[ "$WINDOW_ID_TOOL" -nt scripts/window-id.swift ] || swiftc -O -o "$WINDOW_ID_TOOL" scripts/window-id.swift

# Windows are only created on an awake display: wake it and keep it on for the capture only.
caffeinate -d -u -t 45 &
CAFFEINATE_PID=$!
/bin/sleep 2

# Launch our own instance and only ever terminate that one (never a Runa the user runs, e.g. from Xcode).
WINDOW_ID=""
APP_PID=""
cleanup() {
  [ -n "$APP_PID" ] && kill "$APP_PID" 2>/dev/null || true
  kill "$CAFFEINATE_PID" 2>/dev/null || true
}
trap cleanup EXIT
for attempt in 1 2 3; do
  "$APP/Contents/MacOS/Runa" -ApplePersistenceIgnoreState YES "$@" >/dev/null 2>&1 &
  APP_PID=$!
  for _ in $(seq 1 20); do
    /bin/sleep 0.5
    WINDOW_ID=$("$WINDOW_ID_TOOL" "$APP_PID" 2>/dev/null | head -1 || true)
    [ -n "$WINDOW_ID" ] && break
  done
  [ -n "$WINDOW_ID" ] && break
  kill "$APP_PID" 2>/dev/null || true
  echo "Window not found (attempt $attempt), retrying…" >&2
done
[ -n "$WINDOW_ID" ] || { echo "Runa window not visible — the Mac may be locked or the window stayed in the background." >&2; exit 1; }
/bin/sleep "${RUNA_SCREENSHOT_DELAY:-2}"
# Look again: windows found right at launch can be replaced meanwhile (e.g. when a sheet opens).
WINDOW_ID=$("$WINDOW_ID_TOOL" "$APP_PID" 2>/dev/null | head -1 || true)
[ -n "$WINDOW_ID" ] || { echo "Runa window disappeared before the capture." >&2; exit 1; }

mkdir -p docs/screenshots
screencapture -x -o -l "$WINDOW_ID" "docs/screenshots/$NAME.png"
echo "docs/screenshots/$NAME.png"

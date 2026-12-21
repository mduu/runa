#!/usr/bin/env bash
# Takes the screenshots for the README, light and dark. Then run scripts/readme/closeups.sh.
#   scripts/readme/screenshots.sh              all of them
#   scripts/readme/screenshots.sh "html main"  only these
# A copy of the debug build with its own identifier shows invented repositories (demo.py). It does not touch the
# settings or the library of your own Runa. Do not use other windows while it runs.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="$PWD/.build/readme"
DEMO="$OUT/demo"
SHOTS="$OUT/shots"
APP="$OUT/Runa.app"
ONLY="${1:-}"

xcodebuild -project Runa.xcodeproj -scheme Runa -destination 'platform=macOS' -derivedDataPath .build/DerivedData \
  -skipPackagePluginValidation build CODE_SIGNING_ALLOWED=NO -quiet 2>&1 | grep -E "error:" || true
mkdir -p "$SHOTS"
rm -rf "$APP"
ditto .build/DerivedData/Build/Products/Debug/Runa.app "$APP"
/usr/libexec/PlistBuddy -c "Set CFBundleIdentifier com.marcduerst.runa.demo" "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP" 2>/dev/null
[ .build/window-id -nt scripts/window-id.swift ] || swiftc -O -o .build/window-id scripts/window-id.swift

caffeinate -d -u &
AWAKE=$!
PID=""
cleanup() {
  [ -n "$PID" ] && kill "$PID" 2>/dev/null || true
  kill "$AWAKE" 2>/dev/null || true
}
trap cleanup EXIT

capture() { # name light|dark arguments…
  local file="$SHOTS/$1-$2.png" mode=$2 before window="" try
  shift 2
  before=" $({ pgrep -x Runa || true; } | tr '\n' ' ') "
  # The layout per screen setup of the run before must not change this picture.
  { defaults read com.marcduerst.runa.demo 2>/dev/null || true; } | sed -n 's/^ *"\{0,1\}\(layout\.[^"=]*[^"= ]\)"\{0,1\} = .*/\1/p' |
    while read -r key; do defaults delete com.marcduerst.runa.demo "$key"; done
  # Pairs first: after a lone flag, a value would count as a file to open.
  open -n -a "$APP" --env RUNA_SUPPORT_DIRECTORY="$DEMO/support" --args -appearance "$mode" \
    -updates.automaticChecks NO -git.autoFetch NO -ApplePersistenceIgnoreState YES -terminal.shell "$DEMO/shell" "$@"
  for try in $(seq 100); do
    for PID in $(pgrep -x Runa || true); do case "$before" in *" $PID "*) PID="" ;; *) break ;; esac; done
    [ -n "$PID" ] && break
    sleep 0.1
  done
  [ -n "$PID" ] || { echo "Runa did not start" >&2; return 1; }
  # Settled: the window is there, and two pictures in a row are the same.
  for try in $(seq 40); do
    sleep 0.7
    window=$(.build/window-id "$PID" 2>/dev/null | head -1 || true)
    [ -n "$window" ] && screencapture -x -o -l "$window" "$file" 2>/dev/null || continue
    # Before the window opens, only the menu bar is there.
    [ "$(sips -g pixelHeight "$file" | awk '/pixelHeight/ { print $2 }')" -gt 600 ] || continue
    cmp -s "$file" "$file.last" && [ "$try" -gt 4 ] && break
    cp "$file" "$file.last"
  done
  rm -f "$file.last"
  lsappinfo info -only pid "$(lsappinfo front)" | grep -q "pid = $PID " || echo "  not in front: $file"
  kill "$PID"
  while kill -0 "$PID" 2>/dev/null; do sleep 0.1; done
  PID=""
}

shot() { # name arguments…
  [ -z "$ONLY" ] || case " $ONLY " in *" $1 "*) ;; *) return 0 ;; esac
  local name=$1 mode
  shift
  for mode in light dark; do
    python3 scripts/readme/demo.py "$DEMO"
    capture "$name" "$mode" "$@"
  done
  echo "$name"
}

H="$DEMO/harbor"
shot main --open "$H/specs/architecture.md" --show claude
shot changes --open "$H/specs/delivery.md" --show changes --show history
shot chat --open "$H/specs/delivery.md" --show order
shot html --open "$H/README.md"
shot rewrite --open "$H/specs/delivery.md" --show writing-tools
shot terminal --open "$H/specs/delivery.md" --show terminal
shot commit --open "$H/specs/delivery.md" --show commit
shot page --open "$H/specs/architecture.md" --show folder
shot pullrequest --open "$DEMO/trees/offline-queue/specs/offline.md" --show pull-request
shot quickopen --open "$H/specs/architecture.md" --show quickopen
echo "Done: $SHOTS"

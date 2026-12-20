#!/usr/bin/env bash
# Cuts the pictures of the README (light and dark) from the screenshots. Run scripts/readme/screenshots.sh first.
# Regions: x,y,w,h in points of the window, which is 1280 points wide.
set -euo pipefail
cd "$(dirname "$0")/../.."
SHOTS=.build/readme/shots
OUT=assets/readme
TOOL=.build/closeup
RAW=.build/readme/closeup.png
mkdir -p "$OUT"
[ "$TOOL" -nt scripts/readme/closeup.swift ] || swiftc -O -o "$TOOL" scripts/readme/closeup.swift

closeup() { # name h|v screenshot:region…
  local name=$1 layout=$2 mode spec
  shift 2
  for mode in light dark; do
    local regions=()
    for spec in "$@"; do regions+=("$SHOTS/${spec%%:*}-$mode.png:${spec#*:}"); done
    "$TOOL" "$RAW" "$mode" "$layout" "${regions[@]}"
    # Sharp on a Retina display, and not larger than GitHub shows it.
    [ "$(sips -g pixelWidth "$RAW" | awk '/pixelWidth/ { print $2 }')" -le 1800 ] \
      || sips --resampleWidth 1800 "$RAW" >/dev/null
    sips -s format jpeg -s formatOptions 88 "$RAW" --out "$OUT/$name-$mode.jpg" >/dev/null
  done
  echo "$name"
}

closeup app v main:0,0,1280,820
closeup changes h changes:284,136,692,676 changes:984,92,292,330
closeup claude h chat:284,86,692,552 chat:982,262,298,552
closeup rewrite v rewrite:420,663,720,133
closeup html v html:380,80,790,560
closeup diagram v main:286,206,676,210
closeup worktrees v main:4,96,274,674
closeup page v page:456,176,648,444
closeup pullrequest v pullrequest:340,195,600,428
closeup open v quickopen:324,104,626,418
closeup terminal v terminal:281,463,780,126

#!/usr/bin/env bash
# Builds the styled installer DMG: a fjord background with an ember arrow, the app on the left,
# Applications on the right, Runa's icon as the volume icon. Uses dmgbuild (pinned with hashes in
# requirements.txt, in a venv under .build), which writes the
# Finder layout directly — no Finder automation, nothing pops up.
#
#   scripts/dmg/make-dmg.sh <Runa.app> <out.dmg> <volume name>
set -euo pipefail
APP="$1"
DMG="$2"
VOLNAME="$3"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
VENV="$ROOT/.build/dmg-venv"
DMGBUILD_VERSION="1.6.5"

if [[ ! -x "$VENV/bin/dmgbuild" ]] || ! "$VENV/bin/pip" show dmgbuild 2>/dev/null | grep -q "^Version: ${DMGBUILD_VERSION}$"; then
  echo "▸ Installing dmgbuild ${DMGBUILD_VERSION}…"
  python3 -m venv "$VENV"
  "$VENV/bin/pip" install --quiet --disable-pip-version-check --require-hashes -r "$HERE/requirements.txt"
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

ICNS="$APP/Contents/Resources/AppIcon.icns"
[[ -f "$ICNS" ]] || { echo "No AppIcon.icns in $APP" >&2; exit 1; }

echo "▸ Rendering the DMG background…"
# The icon comes from the built app, so the DMG always shows the current one.
sips -s format png -Z 1024 "$ICNS" --out "$WORK/AppIcon.png" >/dev/null
swift "$HERE/make-background.swift" "$WORK/AppIcon.png" "$WORK"
tiffutil -cathidpicheck "$WORK/background.png" "$WORK/background@2x.png" -out "$WORK/background.tiff" \
  >/dev/null

DEFINES=(-D "app=$APP" -D "background=$WORK/background.tiff" -D "volume_icon=$ICNS")

echo "▸ Building the DMG…"
rm -f "$DMG"
"$VENV/bin/dmgbuild" -s "$HERE/settings.py" "${DEFINES[@]}" "$VOLNAME" "$DMG" >/dev/null

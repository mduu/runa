#!/usr/bin/env bash
# Builds Runa (Release) and copies it to /Applications. Quit Runa first.
#   DESTINATION=~/Applications scripts/install.sh   # a different folder
set -euo pipefail
cd "$(dirname "$0")/.."

DESTINATION="${DESTINATION:-/Applications}"
DERIVED="$PWD/.build/DerivedData"
if pgrep -xq Runa; then
  echo "Runa is running. Quit it first." >&2
  exit 1
fi
xcodebuild -project Runa.xcodeproj -scheme Runa -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED" -skipPackagePluginValidation build -quiet
APP="$DERIVED/Build/Products/Release/Runa.app"
codesign --verify --deep --strict "$APP"
ditto "$APP" "$DESTINATION/Runa.app"
echo "✅ $DESTINATION/Runa.app"

#!/usr/bin/env bash
# Publishes the DMG built by scripts/release.sh as a GitHub Release (tag v<version>), with notes listing the
# commits since the previous release. Run it only when you want colleagues to get this version.
#
#   scripts/release.sh && scripts/publish.sh            # build, then publish
#   scripts/publish.sh --draft                          # create a draft release to review on GitHub first
#
# Download link for others: https://github.com/mduu/runa/releases/latest
set -euo pipefail
cd "$(dirname "$0")/.."

DRAFT=()
[[ "${1:-}" == "--draft" ]] && DRAFT=(--draft)

DMG=$(ls .build/release/Runa-*.dmg 2>/dev/null | head -1 || true)
[[ -n "$DMG" ]] || { echo "No DMG in .build/release — run scripts/release.sh first." >&2; exit 1; }
VERSION=$(basename "$DMG" .dmg | sed 's/^Runa-//')
TAG="v$VERSION"

# The DMG must be the build of the checked-out version (not one left over from an earlier build).
HEAD_VERSION=$(git show HEAD:Runa.xcodeproj/project.pbxproj | grep -m1 'MARKETING_VERSION = ' | sed -E 's/.*= ([^;]+);/\1/')
[[ "$VERSION" == "$HEAD_VERSION" ]] || {
  echo "$DMG is version $VERSION, but HEAD is $HEAD_VERSION — run scripts/release.sh first." >&2
  exit 1
}

xcrun stapler validate "$DMG" >/dev/null || { echo "$DMG is not notarized." >&2; exit 1; }
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || { echo "Commit your changes first." >&2; exit 1; }
git fetch --quiet --tags origin
[[ "$(git rev-parse HEAD)" == "$(git rev-parse '@{u}')" ]] || { echo "Push main first." >&2; exit 1; }
if gh release view "$TAG" >/dev/null 2>&1; then echo "Release $TAG exists already." >&2; exit 1; fi

PREVIOUS=$(git describe --tags --abbrev=0 --match 'v[0-9]*' HEAD 2>/dev/null || true)
RANGE=${PREVIOUS:+$PREVIOUS..}HEAD
NOTES=$(mktemp)
trap 'rm -f "$NOTES"' EXIT
{
  echo "## Install"
  echo
  echo "Download **Runa-$VERSION.dmg**, open it and drag Runa into Applications."
  echo "The AI features need [Claude Code](https://docs.claude.com/en/docs/claude-code)."
  echo
  if [[ -n "$PREVIOUS" ]]; then
    echo "## Changes since $PREVIOUS"
    echo
    # Only what changes the app: no version bumps, and no commit that changes only docs (README, specs, pictures).
    for commit in $(git log --no-merges --format=%H "$RANGE"); do
      if git diff-tree --no-commit-id --name-only -r "$commit" |
        grep -q -v -E '^(README\.md|specs/|docs/|assets/|.*\.md$)'; then
        git log -1 --format='- %s' "$commit"
      fi
    done | grep -v -E '^- Bump (version|build number)' || true
  else
    echo "First published release. See the [README](https://github.com/mduu/runa#readme) for what Runa does."
  fi
} > "$NOTES"

# gh creates the tag on the pushed commit only when the release is created, so a failed upload leaves no tag behind.
gh release create "$TAG" "$DMG" --target "$(git rev-parse HEAD)" --title "Runa $VERSION" --notes-file "$NOTES" \
  ${DRAFT[@]+"${DRAFT[@]}"}
echo "✅ https://github.com/mduu/runa/releases/tag/$TAG"

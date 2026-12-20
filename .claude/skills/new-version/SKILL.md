---
name: new-version
description: Build a new Runa version for testing and put the DMG on iCloud Drive (commit, bump version, signed + notarized DMG, push). Use when the user asks for a "new version", "neue Version", "/new-version" or a build on iCloud Drive. Does NOT publish on GitHub — that is /publish-release.
---

# New version (iCloud Drive)

Adapted from Sylvra and Mina.

1. **Check**: `scripts/lint.sh` and `scripts/test.sh` must pass. Uncommitted work: commit it in small, focused commits (imperative messages, no `Co-Authored-By` trailer).
2. **Bump** in `Runa.xcodeproj/project.pbxproj` — both values, two occurrences each (Debug and Release):
   - `MARKETING_VERSION` (patch +1, e.g. 0.1.4 → 0.1.5)
   - `CURRENT_PROJECT_VERSION` (+1)
   Verify with `grep -c` that both occurrences of each changed, commit `Bump version to <version>`.
3. **Build**: `scripts/release.sh` (archive, Developer ID, DMG, notarize, staple; several minutes — run in the background). Output: `.build/release/Runa-<version>.dmg`. If notarization credentials are missing on this Mac, tell the user to run `xcrun notarytool store-credentials runa-notary --apple-id <apple-id> --team-id <team-id>` (`!` prefix) — or build with `SKIP_NOTARIZE=1` only if they agree.
4. **iCloud Drive**: copy the DMG to `~/Library/Mobile Documents/com~apple~CloudDocs/` and delete older `Runa-*.dmg` there.
5. **Push** `main`.
6. Report version, build number and that the DMG is on iCloud Drive. Do not create a GitHub release.

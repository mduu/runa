---
name: publish-release
description: Publish a Runa build as a GitHub Release (tag v<version>, upload the notarized DMG). Only when the user explicitly asks to release/publish a build ("/publish-release", "release das", "auf GitHub veröffentlichen").
---

# Publish a release on GitHub

Taken over from Sylvra. Publishing is outward-facing: only on the user's explicit request. If `scripts/publish.sh` does not exist yet, say so and stop.

1. **Which build**: the version in `Runa.xcodeproj/project.pbxproj` at `HEAD`. A notarized `.build/release/Runa-<that version>.dmg` must exist (`xcrun stapler validate`); `publish.sh` refuses a DMG whose version differs from HEAD. If it is missing or for another version, build it first with the `new-version` step 3 (no bump unless HEAD has unreleased changes after the last bump — then ask).
2. **Preconditions** (the script checks them too): working tree committed, `main` pushed, no release `v<version>` yet, `gh auth status` logged in.
3. **Changes in plain words**: read the commits since the previous tag (`git log --no-merges <previous tag>..HEAD`). Write a short Markdown list for the users in the scratchpad: one line for each change that the user can see, in simple words from the user's view. Follow the `asd-ste100` skill.
   - Put related commits into one line. Do not repeat a change in two lines.
   - Leave out version bumps and changes only to docs (README, specs, pictures), tests, lint or scripts.
   - Do not use internal names (types, files, modules).
4. **Publish**: `scripts/publish.sh --changes <file>` — add `--draft` when the user wants to review it on GitHub first. It tags `v<version>`, pushes the tag and creates the release with install notes and the list. Without `--changes`, it lists the commit subjects.
5. **Report** the release URL and the download link: https://github.com/mduu/runa/releases/latest. Then show the release notes exactly as they are on GitHub: read them with `gh release view v<version> --json body --jq .body`.

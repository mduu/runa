#!/usr/bin/env bash
# Lint: SwiftLint (rules) + swift format (formatting check).
set -euo pipefail
cd "$(dirname "$0")/.."

PATHS=(App Packages/RunaKit/Sources Packages/RunaKit/Tests)

if command -v swiftlint >/dev/null 2>&1; then
  swiftlint lint --strict --quiet
else
  echo "⚠️  swiftlint not installed — skipping (brew install swiftlint)" >&2
fi

swift format lint --strict --recursive "${PATHS[@]}" Packages/RunaKit/Package.swift
echo "✅ Lint passed"

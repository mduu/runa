#!/usr/bin/env bash
# Format all Swift sources in place with swift format.
set -euo pipefail
cd "$(dirname "$0")/.."
swift format format --in-place --recursive App Packages/RunaKit/Sources Packages/RunaKit/Tests Packages/RunaKit/Package.swift
echo "✅ Formatted"

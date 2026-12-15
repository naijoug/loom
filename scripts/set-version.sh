#!/bin/bash
# Sets the version shared by Loom.app, loomd and the loom CLI.
# usage: scripts/set-version.sh 0.2.0 [BUILD]   (BUILD defaults to the current build + 1)
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:?usage: scripts/set-version.sh VERSION [BUILD]}"
[[ "$version" =~ ^[0-9]+(\.[0-9]+){1,2}(-[0-9A-Za-z.]+)?$ ]] || { echo "invalid version: $version" >&2; exit 2; }
swift_file=src/Core/LoomCore/Release/LoomVersion.swift
current=$(sed -nE 's/.*static let current = LoomVersion\(marketing: "[^"]*", build: ([0-9]+)\).*/\1/p' "$swift_file")
build="${2:-$((current + 1))}"
[[ "$build" =~ ^[0-9]+$ ]] || { echo "invalid build: $build" >&2; exit 2; }
printf '%s\n' "$version" > VERSION
sed -i '' -E "s/(static let current = LoomVersion\(marketing: )\"[^\"]*\", build: [0-9]+\)/\1\"$version\", build: $build)/" "$swift_file"
sed -i '' -E "s/^(    MARKETING_VERSION: ).*/\1\"$version\"/; s/^(    CURRENT_PROJECT_VERSION: ).*/\1\"$build\"/" src/macOS/project.yml
(cd src/macOS && xcodegen generate >/dev/null)
echo "Loom $version ($build)"

#!/bin/bash
# Sets the version shared by Loom.app, loomd and the loom CLI.
# usage: scripts/set-version.sh 0.2.0 [BUILD]
# BUILD is the local date and time as YYMMDDHHmm, e.g. 2612232040; it defaults to now.
# Sparkle and loomd compare builds as numbers, so a new build must be higher than the last one.
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:?usage: scripts/set-version.sh VERSION [BUILD]}"
[[ "$version" =~ ^[0-9]+(\.[0-9]+){1,2}(-[0-9A-Za-z.]+)?$ ]] || { echo "invalid version: $version" >&2; exit 2; }
swift_file=src/Core/LoomCore/Release/LoomVersion.swift
current=$(sed -nE 's/.*static let current = LoomVersion\(marketing: "[^"]*", build: ([0-9]+)\).*/\1/p' "$swift_file")
build="${2:-$(date +%y%m%d%H%M)}"
[[ "$build" =~ ^[0-9]{10}$ ]] && [ "$(date -j -f %y%m%d%H%M "$build" +%y%m%d%H%M 2>/dev/null)" = "$build" ] \
  || { echo "invalid build (YYMMDDHHmm): $build" >&2; exit 2; }
[ "$build" -gt "$current" ] || { echo "build $build is not higher than the current $current" >&2; exit 2; }
printf '%s\n' "$version" > VERSION
sed -i '' -E "s/(static let current = LoomVersion\(marketing: )\"[^\"]*\", build: [0-9]+\)/\1\"$version\", build: $build)/" "$swift_file"
sed -i '' -E "s/^(    MARKETING_VERSION: ).*/\1\"$version\"/; s/^(    CURRENT_PROJECT_VERSION: ).*/\1\"$build\"/" src/macOS/project.yml
(cd src/macOS && xcodegen generate >/dev/null)
echo "Loom $version ($build)"

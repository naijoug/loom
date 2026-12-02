#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
artifacts="$PWD/.build/desktop"
pidfile="$artifacts/preview.pid"
case "${1:-desktop}" in
  stop)
    if [[ -f "$pidfile" ]]; then
      pid=$(cat "$pidfile")
      if [[ "$(ps -p "$pid" -o command= || true)" == "$artifacts/Build/Products/Debug/Loom.app/Contents/MacOS/Loom"* ]]; then kill "$pid" || true; fi
      rm -f "$pidfile"
    fi ;;
  build|desktop)
    xcodebuild -quiet -project LoomDesktop.xcodeproj -scheme Loom -configuration Debug -derivedDataPath "$artifacts" build
    if [[ "${1:-desktop}" == desktop ]]; then
      "$artifacts/Build/Products/Debug/Loom.app/Contents/MacOS/Loom" >"$artifacts/preview.log" 2>&1 &
      echo $! >"$pidfile"
    fi ;;
  *) echo "usage: scripts/debug.sh [desktop|build|stop]" >&2; exit 2 ;;
esac

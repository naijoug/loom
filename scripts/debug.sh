#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
artifacts="$PWD/.build/desktop"
case "${1:-desktop}" in
  build|desktop)
    xcodebuild -quiet -project src/macOS/LoomDesktop.xcodeproj -scheme Loom -configuration Debug -derivedDataPath "$artifacts" build
    [[ "${1:-desktop}" == build ]] && exit 0 ;;
  stop) ;;
  *) echo "usage: scripts/debug.sh [desktop|build|stop]" >&2; exit 2 ;;
esac
python3 - "$artifacts" "${1:-desktop}" <<'PY'
import os
from pathlib import Path
import signal
import subprocess
import sys
import time
import uuid

root = Path(sys.argv[1]).resolve()
pidfile = root / "preview.pid"
app = root / "Build/Products/Debug/Loom.app"
exe = str(app / "Contents/MacOS/Loom")
def processes():
    lines = subprocess.check_output(["ps","-ww","-axo","pid=,command="],text=True).splitlines()
    return dict((int(pid),cmd) for pid,cmd in (line.strip().split(None,1) for line in lines if len(line.strip().split(None,1)) == 2))

if pidfile.exists():
    fields = pidfile.read_text().splitlines()
    if fields and fields[0].isdigit():
        pid = int(fields[0])
        # Recognize the previous script's pid-only file using the exact binary path.
        expected = exe + (" --loom-preview=" + fields[1] if len(fields) == 2 else "")
        if processes().get(pid) == expected:
            os.kill(pid,signal.SIGTERM)
            for _ in range(50):
                if processes().get(pid) != expected: break
                time.sleep(.05)
            else: sys.exit("Preview is still shutting down")
    pidfile.unlink(missing_ok=True)
if sys.argv[2] == "stop": sys.exit(0)
token = uuid.uuid4().hex
profile = os.environ.get("LOOM_DATA_DIR",str(root/"preview-data"))
subprocess.run(["open","-n","--env","LOOM_DATA_DIR="+profile,str(app),"--args","--loom-preview="+token],check=True)
for _ in range(80):
    for pid,cmd in processes().items():
        if cmd == exe + " --loom-preview="+token:
            pidfile.write_text(f"{pid}\n{token}\n")
            print("Loom preview:",profile)
            sys.exit(0)
    time.sleep(.1)
sys.exit("Launch Services did not start the requested preview")
PY

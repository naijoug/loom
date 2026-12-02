"""Offline CLI/SQLite integration and process-group recovery using a deterministic peer."""
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

cli = str(Path(sys.argv[1]).resolve())
fixture = Path(__file__).resolve().parents[1] / "Tests/Fixtures/claude"

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    repo = root / "project"
    repo.mkdir()
    (repo/"Config.swift").write_text("enum Config {\n    static let limit = 37\n}\n")
    child_file = root/"child.pid"
    env = dict(os.environ, LOOM_DATA_DIR=str(root/"data"), LOOM_CLAUDE_PATH=str(fixture), LOOM_TEST_CHILD=str(child_file))

    def run(*args, status=0):
        result = subprocess.run([cli,*args],env=env,capture_output=True,text=True,timeout=15)
        assert result.returncode == status,(args,result.returncode,result.stderr)
        return result.stdout.strip()

    project = run("project","add",str(repo))
    chat = run("chat","new","--project",project,"--agent","claude")
    assert run("chat","send",chat,"--question","one","--request-id","r1") == "First answer."
    run("chat","send",chat,"--question","one","--request-id","r1")
    assert len(json.loads(run("chat","show",chat,"--json"))) == 1
    assert run("chat","send",chat,"--question","two") == "Native resume."
    for sig, expected in [(signal.SIGINT,"cancelled"),(signal.SIGKILL,"interrupted")]:
        child_file.unlink(missing_ok=True)
        p = subprocess.Popen([cli,"chat","send",chat,"--question","WAIT"],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        deadline = time.monotonic()+6
        while not child_file.exists() and time.monotonic()<deadline: time.sleep(.03)
        child = int(child_file.read_text())
        run("chat","send",chat,"--question","busy",status=1)
        p.send_signal(sig)
        p.wait(timeout=5)
        assert json.loads(run("chat","show",chat,"--json"))[-1]["status"] == expected
        for attempt in range(100):
            try: os.kill(child,0)
            except ProcessLookupError: break
            time.sleep(.03)
        else: raise AssertionError("Tool survived host exit")
    run("chat","send",chat,"--question","WAIT","--timeout-seconds","1",status=124)
    p = run("research","new","--project",project,"--agent","claude","--question","limit?","--json")
    study = json.loads(p.splitlines()[0])["id"]
    ref = json.loads(run("research","sources",study,"--json"))
    assert ref["verified"] == "true"
    assert "37" in run("research","source",study,"--turn",ref["turn"],"--index",ref["index"])
    run("research","ask",study,"--question","again?")
    run("research","ask",study,"--question","edit","--allow-write",status=2)
    run("research","ask",study,"--question","RETRY",status=1)
    run("research","retry",study)
    history = json.loads(run("research","show",study,"--json"))
    assert [t["status"] for t in history[-2:]] == ["failed","completed"]
    run("research","retry",study,status=2)
    run("research","new","--agent","claude","--question","No project")
    print("Passed: Chat, resume, idempotency, concurrency, stop, timeout, host death, Research and source navigation")

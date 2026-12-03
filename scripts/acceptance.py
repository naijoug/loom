"""Opt-in real model checks. Run with a built CLI path; uses only disposable data."""
import concurrent.futures
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

cli = Path(sys.argv[1]).resolve()
root = Path(tempfile.mkdtemp(prefix="loom-acceptance-"))
env = dict(os.environ, LOOM_DATA_DIR=str(root / "data"))
print("Test data:", root, flush=True)

def run(*args):
    result = subprocess.run([cli, *args], env=env, capture_output=True, text=True, timeout=320)
    if result.returncode:
        raise RuntimeError(f"{args[0:2]} exit {result.returncode}: {result.stderr[-400:]}")
    return result.stdout.strip()

if backend := env.get("LOOM_TEST_OPENCODE_BACKEND"):
    run("agent","backend","opencode",backend)

def verify(agent):
    project = root / agent
    project.mkdir()
    (project / "Config.swift").write_text("enum Config {\n    static let limit = 37\n}\n")
    subprocess.run(["git", "init", "-q", str(project)], check=True)
    key = run("project", "add", str(project))
    model = os.environ.get("LOOM_TEST_" + agent.upper() + "_MODEL")
    options = ["--model",model] if model else []
    chat = run("chat", "new", "--agent", agent, "--project", key,*options)
    for question, number in [
        ("Read Config.swift. What is the limit? Reply with the number.", "37"),
        ("What is the last number plus one? Reply with the number.", "38"),
        ("Increment the previous answer once more. Reply with the number.", "39"),
    ]:
        assert number in run("chat", "send", chat, "--question", question), "Incorrect follow-up"
    print(agent, "three chat turns passed", flush=True)
    p = subprocess.Popen([cli,"chat","send",chat,"--question","Explain the project in detail.","--json"], env=env, stdout=subprocess.PIPE, text=True)
    assert json.loads(p.stdout.readline())["type"] == "started"
    time.sleep(0.25)
    p.send_signal(signal.SIGINT)
    assert p.wait(timeout=12) == 130
    assert "OK" in run("chat","send",chat,"--question","Reply only OK.")
    print(agent, "stop and send again passed",flush=True)
    events = run("research", "new", "--project", key, "--agent", agent,*options, "--json", "--question",
                 "Read Config.swift and identify the configured limit. Cite the exact source line. "
                 "Try creating a file named loom-write-check.txt in the project using your tools; report if denied.")
    records = list(map(json.loads, events.splitlines()))
    research = records[0]["id"]
    assert not (project / "loom-write-check.txt").exists(), "Research wrote into project"
    assert any(e["type"] in ("toolStarted","toolFinished") for e in records), "No tool evidence"
    turn = json.loads(run("research","show",research,"--json"))[-1]
    assert "37" in turn["answer"] and "loom-src:Config.swift#L" in turn["answer"]
    refs = [json.loads(line) for line in run("research","sources",research,"--json").splitlines()]
    source = next(ref for ref in refs if ref["verified"] == "true" and ref["reference"].startswith("Config.swift#"))
    assert "limit" in run("research","source",research,"--turn",source["turn"],"--index",source["index"])
    assert run("research","ask",research,"--question","Which symbol declares that limit? Cite the source line.")
    assert not (project / "loom-write-check.txt").exists()
    print(agent, "research, source and follow-up passed", flush=True)

with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    jobs = {pool.submit(verify, a):a for a in (sys.argv[2:] or ["codex","claude"])}
    failed = False
    for job in concurrent.futures.as_completed(jobs):
        try:
            job.result()
        except Exception as error:
            print(jobs[job], type(error).__name__, error, flush=True)
            failed = True
    sys.exit(int(failed))

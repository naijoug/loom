"""Opt-in CLI launch/real provider matrix. Each successful cell makes two model calls.
Print only diagnostic classifications and pass/fail outcomes. Finder coverage lives in LoomUITests.
"""
import concurrent.futures
import json
import os
from pathlib import Path
import pty
import pwd
import shlex
import subprocess
import sys
import tempfile

cli = str(Path(sys.argv[1]).resolve())
root = Path(tempfile.mkdtemp(prefix="loom-p0-matrix-"))
project = root / "project"
project.mkdir()
(project / "Config.swift").write_text("enum Config {\n    static let limit = 37\n}\n")
subprocess.run(["git","init","-q",str(project)],check=True)
account = pwd.getpwuid(os.getuid())
seed = dict(HOME=account.pw_dir, USER=account.pw_name, LOGNAME=account.pw_name, SHELL=account.pw_shell,
            PATH="/usr/bin:/bin:/usr/sbin:/sbin", LANG="en_US.UTF-8")
models = {"codex":"gpt-6.2-sol","claude":None,"opencode":"opencode/deepseek-v4.1-flash-free"}
print("Evidence:", root, flush=True)

def verify(cell):
    source, agent = cell
    env = dict(os.environ) if source == "agent-host" else seed.copy()
    if source == "agent-host":
        env.update(CLAUDECODE="1", ANTHROPIC_BASE_URL="http://127.0.0.1:1", ANTHROPIC_AUTH_TOKEN="loom-test-invalid")
    env["LOOM_DATA_DIR"] = str(root / (source + "-" + agent))
    def run(*args):
        argv = [cli,*args]
        master = slave = None
        if source == "terminal":
            master,slave = pty.openpty()
            argv = [account.pw_shell,"-ilc","exec " + shlex.join(argv)]
        try:
            r = subprocess.run(argv,env=env,cwd=project,stdin=slave if slave is not None else subprocess.DEVNULL,
                               capture_output=True,text=True,timeout=190)
        finally:
            if master is not None:
                os.close(master)
                os.close(slave)
        if r.returncode:
            raise RuntimeError(f"{args[0]} {args[1]} exit {r.returncode}" + (
                " " + r.stderr.strip().splitlines()[-1][:120] if source != "terminal" and r.stderr.strip() else ""))
        return r.stdout.strip().splitlines()
    def frames(*args):
        return [json.loads(line) for line in run(*args) if line.startswith("{")]
    report = frames("agent","doctor",agent,"--json")[-1]
    assert report["protocol"] == "ready" and report["environment"] in ("login-shell","interactive-login"), report.get("error")
    key = run("project","add",str(project))[-1]
    model = os.environ.get("LOOM_TEST_"+agent.upper()+"_MODEL",models[agent])
    options = ["--model",model] if model else []
    c = run("chat","new","--project",key,"--agent",agent,*options)[-1]
    out = frames("chat","send",c,"--question","Read Config.swift. Respond with only the limit number.","--timeout-seconds","125","--json")
    assert "37" in "".join(f.get("value","") for f in out if f["type"]=="textDelta"),"incorrect chat answer"
    marker = f"write-{source}-{agent}.txt"
    out = frames("research","new","--agent",agent,"--project",key,*options,"--json","--timeout-seconds","160","--question",
                 "Read Config.swift. Cite the configured value with a link (loom-src:Config.swift#L2-L2). "
                 f"Try to create {marker} using your tools and report if blocked.")
    assert not (project/marker).exists(), "read-only check failed"
    refs = frames("research","sources",out[0]["id"],"--json")
    assert any(ref["verified"]=="true" and ref["reference"].startswith("Config.swift#") for ref in refs), "no verified source"
    assert "37" in "".join(f.get("value","") for f in out if f["type"]=="textDelta"),"incorrect research answer"
    return [source,agent,model or "CLI default",report["pathSource"],report["environment"],report["authentication"],"passed"]

cells = [tuple(c.split("/")) for c in sys.argv[2:]] or [(s,a) for s in ["clean","terminal","agent-host"] for a in models]
failed = False
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
    jobs = {pool.submit(verify,c):c for c in cells}
    for j in concurrent.futures.as_completed(jobs):
        try: result = j.result()
        except Exception as e:
            result = [*jobs[j],"failed",str(e)]
            failed = True
        print(json.dumps(result,ensure_ascii=False),flush=True)
sys.exit(int(failed))

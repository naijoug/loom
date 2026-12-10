"""Opt-in real Chat/Research from the actual .app opened via macOS Launch Services."""
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import uuid

cli, app = (Path(p).resolve() for p in sys.argv[1:3])
agents = sys.argv[3:] or ["codex","claude","opencode"]
root = Path(tempfile.mkdtemp(prefix="loom-p0-desktop-")).resolve()
project = root/"project"
project.mkdir()
(project/"Config.swift").write_text("enum Config {\n    static let limit = 37\n}\n")
env = dict(os.environ,LOOM_DATA_DIR=str(root/"data"))
print("Desktop evidence:",root,flush=True)
def run(*args):
    return subprocess.check_output([cli,*args],cwd=project,env=env,text=True).strip()
key = run("project","add",str(project))
cases = []
# A new empty research is a supported Core entity; seed the same state that the
# desktop's new form creates so that every agent/model gets the same UI flow.
import socket
endpoint = json.loads(run("runtime","info"))["socket"]
def research_session(params):
    with socket.socket(socket.AF_UNIX) as sock, sock.makefile("rb") as reader:
        sock.connect(endpoint)
        for method, fields in [("hello", {"major":"1","frameLimit":str(16 << 20)}), ("conversation.new",params)]:
            sock.sendall(json.dumps(dict(jsonrpc="2.0",id=1,method=method,params=fields)).encode()+b"\n")
            result = json.loads(reader.readline())["result"]
        return result["id"]
for agent in agents:
    model = {"codex":"gpt-6.2-sol","opencode":"opencode/deepseek-v4.1-flash-free"}.get(agent)
    c = run("chat","new","--agent",agent,"--project",key,*(["--model",model] if model else []))
    r = research_session(dict(kind="research", project=key, agent=agent, request=str(uuid.uuid4()),
                              **({"model":model} if model else {})))
    cases.append(dict(agent=agent,chat=c,research=r))
ids = json.dumps(cases)
env.update(TEST_RUNNER_LOOM_P0_MATRIX_IDS=ids,TEST_RUNNER_LOOM_P0_MATRIX_APP=str(app))
tag = uuid.uuid4().hex
subprocess.run(["open","-n","--env","LOOM_DATA_DIR="+env["LOOM_DATA_DIR"],str(app),"--args","--loom-preview="+tag],check=True)
try:
    result=subprocess.run(["xcodebuild","-quiet","-project","src/macOS/LoomDesktop.xcodeproj","-scheme","Loom",
        "-destination","platform=macOS,arch=arm64","-derivedDataPath",".build/desktop","-parallel-testing-enabled","NO",
        "-only-testing:LoomUITests/WorkspaceTests/testP0LaunchServicesMatrix","test"],env=env)
    for item in cases:
        for kind in ("chat","research"):
            turns = json.loads(run(kind,"show",item[kind],"--json"))
            assert turns and turns[-1]["status"]=="completed" and "37" in turns[-1]["answer"],(item["agent"],kind,[(t["status"],t["detail"]) for t in turns])
        assert not (project/("write-"+item["agent"]+".txt")).exists()
        refs=[json.loads(line) for line in run("research","sources",item["research"],"--json").splitlines()]
        assert any(r["verified"]=="true" and r["reference"].startswith("Config.swift#") for r in refs)
        print("Launch Services:",item["agent"],"chat + read-only research passed",flush=True)
    sys.exit(result.returncode)
finally:
    expected = str(app/"Contents/MacOS/Loom")+" --loom-preview="+tag
    for line in subprocess.check_output(["ps","-ww","-axo","pid=,command="],text=True).splitlines():
        f=line.strip().split(None,1)
        if len(f)==2 and f[1]==expected: os.kill(int(f[0]),signal.SIGTERM)

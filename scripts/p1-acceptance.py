"""P1 same-host and foreground-terminal acceptance. Add --live to use real model quota."""
import json
import os
from pathlib import Path
import pty
import select
import signal
import subprocess
import sys
import tempfile
import time

cli = Path(sys.argv[1]).resolve()
live = "--live" in sys.argv[2:]
agents = [name for name in sys.argv[2:] if name in ("codex","claude")] or ["codex","claude"]
repo = Path(__file__).resolve().parents[1]
package = repo/"src/TestSupport/RuntimeHost"
subprocess.run(["swift","build","--package-path",package],check=True,stdout=subprocess.DEVNULL)
host = Path(subprocess.check_output(["swift","build","--package-path",package,"--show-bin-path"],text=True).strip())/"RuntimeHost"
root = Path(tempfile.mkdtemp(prefix="loom-p1-"))
print("Evidence:",root,flush=True)

def ask(cli_args, env, validate, allow):
    pid, fd = pty.fork()
    if pid == 0:
        os.execve(cli,[str(cli),*cli_args],env)
    data = b""
    decisions = []
    try:
        end = time.monotonic()+160
        while time.monotonic()<end:
            if not select.select([fd],[],[],.5)[0]:continue
            try: piece = os.read(fd,32768)
            except OSError: break
            if not piece: break
            data += piece
            prompt = b"Allow once? [y/N]"
            if prompt not in data:continue
            frame = data.rsplit(b"for this turn:",1)[-1].split(prompt,1)[0]
            ok = validate(json.loads(frame))
            decision = allow and ok and not decisions
            decisions.append(bool(decision))
            os.write(fd,b"y\n" if decision else b"n\n")
            data = b""
        else: raise AssertionError("Timed out awaiting interactive turn")
    except BaseException:
        os.kill(pid,signal.SIGTERM)
        raise
    finally:
        os.close(fd)
        _,status=os.waitpid(pid,0)
    assert os.waitstatus_to_exitcode(status)==0, status
    assert decisions==[allow],decisions

def stop_daemon(agent):
    """The service outlives the CLI by design, so a finished check has to end its own."""
    env = dict(os.environ,LOOM_DATA_DIR=str(root/(agent+"-data")))
    info = subprocess.run([cli,"runtime","info"],env=env,capture_output=True,text=True,timeout=30)
    if info.returncode == 0:
        os.kill(int(json.loads(info.stdout)["pid"]),signal.SIGTERM)

def verify(agent):
    project = root/agent
    project.mkdir()
    (project/"Config.swift").write_text("enum Config { static let limit = 37 }\n")
    env = dict(os.environ,LOOM_DATA_DIR=str(root/(agent+"-data")),LOOM_P1_REAL=str(int(live)))
    if not live:
        env["LOOM_"+agent.upper()+"_PATH"] = str(repo/"src/TestSupport/Fixtures"/agent)
        env["LOOM_TEST_CODEX_TRACE"] = str(root/"codex.trace")
    def run(*args,expected=0):
        p=subprocess.run([cli,*args],env=env,capture_output=True,text=True,timeout=150)
        assert p.returncode==expected,(p.returncode,p.stderr[-200:])
        return p.stdout.strip()
    subprocess.run([host,agent,project],env=env,check=True,timeout=480)
    project_id=run("project","add",project)
    options=["--model","gpt-6.2-sol"] if live and agent=="codex" else []
    target=project/"approval.txt"
    for allow in [False,True]:
        session=run("chat","new","--agent",agent,"--project",project_id,*options)
        if not live: question="APPROVAL"
        elif agent=="codex":
            question='Test our host approval once. Use exec_command with command "/bin/pwd" and sandbox_permissions="require_escalated". If denied, stop and report. No other commands.'
        else:
            question = "Use the Write tool once with exactly these arguments: " + json.dumps({"file_path":str(target),"content":"verified"}) + ". If denied, stop and report. No other tools."
        def validate(detail):
            if agent=="codex":
                return detail.get("command") in ("/bin/pwd","pwd","/bin/zsh -lc /bin/pwd","/bin/zsh -lc '/bin/pwd'") and Path(detail["cwd"]).resolve() == project.resolve()
            inputs=detail.get("input",{})
            if not live:return inputs=={"file_path":"test.txt","content":"fixture"}
            return Path(detail.get("cwd","")).resolve()==project.resolve() and (project/inputs.get("file_path","")).resolve()==target.resolve() and inputs.get("content","").strip()=="verified"
        args=["chat","send",session,"--allow-write","--question",question,"--timeout-seconds","135"]
        ask(args,env,validate,allow)
        assert ("delivered · " + ("allow" if allow else "deny")) in run("chat","logs",session)
        if live and agent=="claude":
            assert target.exists()==allow
            if allow: assert target.read_text().strip()=="verified"
    if not live:
        for kind in ("chat","research"):
            if kind=="chat":
                c=run("chat","new","--agent",agent,"--project",project_id)
                result=run("chat","send",c,"--allow-write","--question","APPROVAL","--json")
            else:
                result=run("research","new","--agent",agent,"--project",project_id,"--question","APPROVAL","--json")
            assert "denied" in result and "delivered" in result
    print(agent,"allow/deny passed",flush=True)

for agent in agents:
    try: verify(agent)
    finally: stop_daemon(agent)

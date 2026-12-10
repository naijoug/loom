"""PTY lifecycle using disposable profiles. --login opens the installed OpenCode login UI."""
import json
import os
from pathlib import Path
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import uuid
import base64

cli = Path(sys.argv[1]).resolve()
repo = Path(__file__).resolve().parents[1]

with tempfile.TemporaryDirectory(prefix="loom-p3-") as tmp:
    root = Path(tmp)
    project = root/"project"
    project.mkdir()
    env = dict(os.environ, LOOM_DATA_DIR=str(root/"profile"), LOOM_CLAUDE_PATH=str(repo/"src/TestSupport/Fixtures/terminal-agent"))
    def command(*args):
        return subprocess.check_output([cli,*args],env=env,text=True,timeout=20).strip()
    project_id = command("project","add",project)
    daemon = json.loads(command("runtime","info"))
    def rpc(method, **params):
        with socket.socket(socket.AF_UNIX) as s, s.makefile("rb") as reader:
            s.settimeout(15)
            s.connect(daemon["socket"])
            for name, values in [("hello",dict(major="1",frameLimit=str(16<<20))), ("terminal."+method,params)]:
                s.sendall(json.dumps(dict(jsonrpc="2.0",id="test",method=name,params=values)).encode()+b"\n")
                reply=json.loads(reader.readline())
                if "error" in reply: raise ValueError(reply["error"]["message"])
            return reply["result"]
    class Viewer:
        def __init__(self,tid):
            self.args = dict(id=tid,attachment=str(uuid.uuid4()))
            self.offset = self.written = 0
            self.output = bytearray()
            rpc("attach",**self.args)
        def send(self,s,duplicate=False):
            raw=s.encode()
            p=dict(**self.args,offset=str(self.written),data=base64.b64encode(raw).decode())
            rpc("input",**p)
            if duplicate: rpc("input",**p)
            self.written += len(raw)
        def read(self):
            frame=rpc("read",**self.args,offset=str(self.offset))
            data=base64.b64decode(frame["bytes"])
            assert frame["snapshot"] or frame["next"]==self.offset+len(data)
            if frame["snapshot"]: self.output.clear()
            self.output.extend(data)
            self.offset=frame["next"]
            return frame
        def until(self,test,seconds=12):
            end=time.monotonic()+seconds
            while time.monotonic()<end:
                frame=self.read()
                if test(frame):return frame
            raise AssertionError("Terminal did not reach expected state")
        def detach(self): rpc("detach",**self.args)
    def new(agent="claude",*extra):
        return json.loads(command("terminal","new","--agent",agent,"--project",project_id,"--json",*extra))["id"]
    def listed(tid):
        return next(t for t in json.loads(command("terminal","list","--json")) if t["id"]==tid)
    command("hook","install","claude")
    tid=new()
    a=Viewer(tid)
    a.until(lambda f:b"PTY ready" in a.output)
    assert listed(tid)["status"]=="unknown"
    pid=int((project/"terminal.pid").read_text())
    a.send("hook\n")
    a.until(lambda f:f["status"]=="working" and b"hook installed" in a.output)
    assert not rpc("hook.report",id=tid,run=str(uuid.uuid4()),key="invalid",state="done")
    a.send("spoof\n")
    a.until(lambda f:b"scope tested" in a.output)
    assert listed(tid)["status"]=="working"
    command("hook","uninstall","claude")
    a.send("hook\n")
    a.until(lambda f:a.output.count(b"hook installed")>=2)
    assert listed(tid)["status"]=="unknown"
    a.send("report blocked\n")
    a.until(lambda f:f["status"]=="blocked")
    assert command("permit","list")==""
    a.send("原生终端输入\n",duplicate=True)
    a.until(lambda f:"received=原生终端输入".encode() in a.output)
    rpc("resize",**a.args,columns="103",rows="33")
    a.send("size\n")
    a.until(lambda f:b"size=103x33" in a.output)
    secret = uuid.uuid4().hex
    a.send("secret\n")
    a.until(lambda f:b"secret prompt" in a.output)
    a.send(secret+"\n")
    a.until(lambda f:b"secret consumed" in a.output)
    assert secret.encode() not in a.output
    for path in (root/"profile/runtime-v2").glob("runtime.sqlite*"):
        assert secret.encode() not in path.read_bytes()
    a.send("detached-query\n")
    a.detach()
    time.sleep(.5)
    assert not listed(tid)["attached"] and listed(tid).get("exitCode") is None
    b=Viewer(tid)
    b.until(lambda f:b"device replied" in b.output)
    assert b.output.count("received=原生终端输入".encode())==1
    assert (project/"terminal.pid").read_text()==str(pid)
    try: a.send("stale\n")
    except ValueError: pass
    else: raise AssertionError("Stale viewer wrote input")
    b.send("overflow\n")
    b.until(lambda f:b"end of scrollback" in b.output,seconds=30)
    c=Viewer(tid)
    assert c.read()["snapshot"] and b"end of scrollback" in c.output
    c.send("exit\n")
    c.until(lambda f:f.get("exitCode")==7)
    assert b"last output" in c.output
    key=str(uuid.uuid4())
    stoppable=new("claude","--request-id",key)
    assert new("claude","--request-id",key)==stoppable
    stop_view=Viewer(stoppable)
    stop_view.until(lambda f:b"PTY ready" in stop_view.output)
    stop_view.send("background\n")
    stop_view.until(lambda f:b"background started" in stop_view.output)
    job=int((project/"terminal-job.pid").read_text())
    command("terminal","stop",stoppable)
    stop_view.until(lambda f:f.get("exitCode") is not None)
    for _ in range(80):
        try: os.kill(job,0)
        except ProcessLookupError: break
        time.sleep(.025)
    else: raise AssertionError("Terminal job-control child survived stop")
    second=new()
    d=Viewer(second)
    d.until(lambda f:b"PTY ready" in d.output)
    d.send("hook\n")
    d.until(lambda f:b"hook absent" in d.output)
    child=int((project/"terminal.pid").read_text())
    os.kill(int(daemon["pid"]),signal.SIGKILL)
    for _ in range(100):
        try: os.kill(child,0)
        except ProcessLookupError:break
        time.sleep(.05)
    else: raise AssertionError("PTY child survived daemon death")
    print("Passed controlling PTY, UTF-8, resize, offset replay, screen snapshot, exit, hook scope and process cleanup")
    if "--login" in sys.argv[2:]:
        daemon=json.loads(command("runtime","info"))
        for key in ("HOME","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_STATE_HOME","XDG_CACHE_HOME"):
            folder=root/key
            folder.mkdir()
            env[key]=str(folder)
        for key in ("OPENCODE_CONFIG","OPENCODE_CONFIG_DIR","OPENCODE_API_KEY","OPENAI_API_KEY","ANTHROPIC_API_KEY"):
            env.pop(key,None)
        assert shutil.which("opencode")
        tid=new("opencode","--login","--terminal-env")
        v=Viewer(tid)
        v.until(lambda f:b"provider" in v.output.lower() or b"integration" in v.output.lower(),seconds=30)
        start=v.offset
        v.send("\x1b[B")
        v.until(lambda f:f["next"]>start)
        v.send("\x03")
        print("Installed OpenCode login chooser opened and responded to keyboard navigation")
        command("terminal","stop",tid)

        # Open the installed TUIs with empty account/config directories. Stop at
        # the welcome/login screen, before entering credentials or a model prompt.
        for name in ("codex","claude"):
            binary=shutil.which(name)
            if not binary:
                print(name,"not installed; skipped TUI smoke")
                continue
            env["LOOM_"+name.upper()+"_PATH"]=binary
            for key in ("OPENAI_BASE_URL","ANTHROPIC_BASE_URL","ANTHROPIC_AUTH_TOKEN","CLAUDE_CODE_OAUTH_TOKEN","CODEX_API_KEY"):
                env.pop(key,None)
            env["CODEX_HOME"]=str(root/"codex-home")
            env["CLAUDE_CONFIG_DIR"]=str(root/"claude-home")
            Path(env["CODEX_HOME"]).mkdir(exist_ok=True)
            Path(env["CLAUDE_CONFIG_DIR"]).mkdir(exist_ok=True)
            tid=new(name,"--terminal-env")
            ui=Viewer(tid)
            ui.until(lambda f:name.encode() in ui.output.lower(),seconds=30)
            assert listed(tid).get("exitCode") is None
            ui.detach()
            again=Viewer(tid)
            again.until(lambda f:name.encode() in again.output.lower())
            rpc("resize",**again.args,columns="97",rows="28")
            command("terminal","stop",tid)
            again.until(lambda f:f.get("exitCode") is not None)
            print("Installed",name,"TUI opened, detached, reattached and stopped")

        # A real hook runner may not have a controlling tty. Exercise the exact
        # generated hooks using Claude print mode and a local Messages gateway.
        claude=shutil.which("claude")
        if claude:
            from claude_gateway import endpoint
            gateway,url=endpoint("loom-terminal-fixture")
            try:
                wrapper=root/"claude-print"
                wrapper.write_text("#!/bin/sh\nexec "+shlex.quote(claude)+' "$@" -p "Say OK"\n')
                wrapper.chmod(0o755)
                env.update(LOOM_CLAUDE_PATH=str(wrapper),ANTHROPIC_BASE_URL=url,
                           ANTHROPIC_AUTH_TOKEN="loom-terminal-fixture")
                command("hook","install","claude")
                tid=new("claude","--terminal-env")
                viewer=Viewer(tid)
                states=set()
                def finished(frame):
                    states.add(frame["status"])
                    return frame.get("exitCode") is not None
                result=viewer.until(finished,seconds=60)
                assert result["exitCode"]==0 and gateway.hits>0 and b"OK" in viewer.output
                assert {"working","done"} <= states, states
                command("hook","uninstall","claude")
                print("Installed Claude emitted scoped UserPromptSubmit and Stop reports with a loopback model")
            finally:
                gateway.shutdown()
                gateway.server_close()

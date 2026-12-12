"""Offline ACP contracts. Add --live to compare real OpenCode backends and exercise Copilot."""
import concurrent.futures
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

cli=Path(sys.argv[1]).resolve()
repo=Path(__file__).resolve().parents[1]
fixtures=repo/"src/TestSupport/Fixtures"
with tempfile.TemporaryDirectory(prefix="loom-p4-") as tmp:
    root=Path(tmp)
    project=root/"project";project.mkdir()
    (project/"Config.swift").write_text("enum Config {\n static let limit = 37\n}")
    trace=root/"trace"
    env=dict(os.environ,LOOM_DATA_DIR=str(root/"data"),LOOM_OPENCODE_PATH=str(fixtures/"opencode"))
    def run(*args, status=0, launch_env=env):
        p=subprocess.run([cli,*args],env=launch_env,text=True,capture_output=True,timeout=180)
        assert p.returncode==status,(args,p.returncode,p.stderr[-350:])
        return p.stdout.strip()
    def records():
        return [json.loads(line) for line in trace.read_text().splitlines()]
    def restart():
        pid=int(json.loads(run("runtime","info"))["pid"])
        os.kill(pid,signal.SIGKILL)
        time.sleep(.2)
    def register(key,*extra):
        return run("acp","register",key,"--command",fixtures/"acp-peer","--arguments",json.dumps(["--trace",str(trace),*extra]))
    def send(c,q,*flags,status=0):
        return run("chat","send",c,"--question",q,*flags,status=status)
    def new(id):
        return run("chat","new","--agent",id,"--project",project_id,"--model","fixture/model")
    project_id=run("project","add",project)
    assert register("peer")=="acp.peer"
    run("acp","register","bad","--command",fixtures/"acp-peer","--arguments",'["--wrong-version"]',status=1)
    run("acp","register","peer","--command",fixtures/"acp-peer",status=1)
    restart()
    assert "acp.peer" in run("agent","list","--json") and "acp.bad" not in run("agent","list","--json")
    caps=json.loads(run("agent","doctor","acp.peer","--json"))
    assert caps["protocolVersion"]=="1" and caps["loadSession"]=="true"
    assert json.loads(run("agent","models","acp.peer","--json"))==["fixture/model"]
    c=new("acp.peer")
    send(c,"read-only",status=1)
    run("research","new","--agent","acp.peer","--question","read-only",status=1)
    assert send(c,"first","--allow-write")=="ACP OK"
    restart()
    assert send(c,"second","--allow-write")=="ACP OK"
    assert any(m.get("method")=="session/load" for m in records())
    assert "historical replay" not in run("chat","show",c)
    assert send(c,"HOST-FILE","--allow-write")=="client file write declined"
    assert not (project/"should-not-exist").exists()
    for q,expected in [("ALWAYS","cancelled"),("FOREIGN","reject_once"),("NOREVIEW","reject_once"),("PERMIT","reject_once")]:
        assert send(c,q,"--allow-write")==expected
    assert send(c,"WITHDRAW","--allow-write","--wait-for-approval")=="cancelled"
    caller=subprocess.Popen([cli,"chat","send",c,"--allow-write","--wait-for-approval","--question","PERMIT"],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    for _ in range(120):
        items=run("permit","list","--json")
        if items:break
        time.sleep(.03)
    item=json.loads(items)
    assert "test.txt" in item["detail"] and run("permit","allow",item["id"])=="accepted"
    assert caller.communicate(timeout=10)[0].strip()=="allow_once"
    caller=subprocess.Popen([cli,"chat","send",c,"--allow-write","--json","--question","WAIT"],env=env,stdout=subprocess.PIPE,text=True)
    for line in caller.stdout:
        if json.loads(line)["type"]=="textDelta":
            caller.send_signal(signal.SIGINT);break
    caller.communicate(timeout=10)
    assert caller.returncode==130
    last=json.loads(run("chat","show",c,"--json"))[-1]
    assert last["status"]=="cancelled" and last["answer"]=="streaming tail",last
    n=sum(m.get("method")=="session/prompt" for m in records())
    send(c,"DISCONNECT","--allow-write",status=3)
    assert sum(m.get("method")=="session/prompt" for m in records())==n+1
    register("limited","--no-load")
    limited=new("acp.limited")
    send(limited,"remember first","--allow-write")
    restart()
    send(limited,"again","--allow-write")
    prompt=[m for m in records() if m.get("method")=="session/prompt"][-1]["params"]["prompt"][0]["text"]
    assert "remember first" in prompt
    for suffix,code in [("lost",0),("auth",1)]:
        name=register(suffix,"--"+suffix)
        original=new(name)
        send(original,"earlier","--allow-write")
        restart()
        before=len(records())
        send(original,"new message","--allow-write",status=code)
        frames=records()[before:]
        assert any(m.get("method")=="session/load" for m in frames)
        submitted=[m for m in frames if m.get("method")=="session/prompt"]
        if code:
            assert not submitted and not any(m.get("method")=="session/new" for m in frames)
        else:
            assert len(submitted)==1 and "earlier" in submitted[0]["params"]["prompt"][0]["text"]
    unknown=run("chat","new","--agent","acp.peer","--model","absent","--project",project_id)
    before=len(records())
    send(unknown,"unsupported model","--allow-write",status=1)
    assert json.loads(run("chat","show",unknown,"--json"))[-1]["errorKind"]=="model"
    assert not any(m.get("method")=="session/prompt" for m in records()[before:])
    oc=new("opencode")
    assert send(oc,"first")=="ACP OK"
    research=run("research","new","--agent","opencode","--model","fixture/model","--project",project_id,"--question","limit?","--json")
    rid=json.loads(research.splitlines()[0])["id"]
    assert json.loads(run("research","sources",rid,"--json"))["verified"]=="true"
    unsafe=dict(env,LOOM_TEST_UNSAFE_PROFILE="1")
    run("chat","send",oc,"--question","unsafe",status=1,launch_env=unsafe)
    assert "工具权限" in json.loads(run("chat","show",oc,"--json"))[-1]["detail"]
    wrapper=root/"opencode-mode"
    wrapper.write_text("#!/usr/bin/python3\nimport sys,os\n"
                       +f"peer={str(fixtures/'acp-peer')!r}\ndebug={str(fixtures/'opencode')!r}\n"
                       +f"if sys.argv[1:]==['acp']: os.execv(peer,[peer,'--reject-mode','--trace',{str(trace)!r}])\n"
                       +"os.execv(debug,[debug,*sys.argv[1:]])\n")
    wrapper.chmod(0o755)
    before=len(records())
    run("chat","send",oc,"--question","unconfirmed mode",status=1,launch_env=dict(env,LOOM_OPENCODE_PATH=str(wrapper)))
    assert not any(m.get("method")=="session/prompt" for m in records()[before:])
    run("agent","backend","opencode","run")
    assert send(oc,"switch")=="Chat OK"
    run("agent","backend","opencode","acp")
    assert send(oc,"again")=="ACP OK"
    print("Passed ACP registration, negotiation, native load/replay, session scoping, approval, stop, no resend, Research and backend rollback",flush=True)
    if "--live" in sys.argv[2:]:
        live=dict(os.environ)
        live.setdefault("LOOM_TEST_OPENCODE_MODEL","opencode/deepseek-v4.1-flash-free")
        for mode in ["run","acp"]:
            subprocess.run([sys.executable,repo/"scripts/acceptance.py",cli,"opencode"],
                           env=dict(live,LOOM_TEST_OPENCODE_BACKEND=mode),check=True)
        run("acp","register","copilot","--command","copilot","--arguments",'["--acp","--stdio"]')
        copilot=run("chat","new","--project",project_id,"--agent","acp.copilot")
        assert "37" in send(copilot,"Remember 37. Respond only with this number. Do not use tools.","--allow-write")
        assert "39" in send(copilot,"Add two to the previous answer. Number only. Do not use tools.","--allow-write")
        print("Installed Copilot completed two ACP turns",flush=True)

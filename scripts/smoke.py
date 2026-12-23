"""Offline CLI/SQLite integration and process-group recovery using a deterministic peer."""
import concurrent.futures
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

cli = str(Path(sys.argv[1]).resolve())
fixture = Path(__file__).resolve().parents[1] / "src/TestSupport/Fixtures/claude"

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

    def restart_runtime():
        pid = int(json.loads(run("runtime","info"))["pid"])
        os.kill(pid, signal.SIGKILL)
        time.sleep(.15)

    project = run("project","add",str(repo))
    chat = run("chat","new","--project",project,"--agent","claude")
    assert run("chat","send",chat,"--question","one","--request-id","r1") == "First answer."
    run("chat","send",chat,"--question","one","--request-id","r1")
    assert len(json.loads(run("chat","show",chat,"--json"))) == 1
    assert run("chat","send",chat,"--question","two") == "Native resume."
    # Claude reports per-turn usage and a running cost; Loom stores each turn's share.
    for t in json.loads(run("chat","show",chat,"--json")):
        m = t["metrics"]
        assert m["finished"] >= m["started"] > 0, m
        assert m["usage"] == {"input":1012,"cached":900,"cacheWrite":100,"output":40,"context":1012,"contextWindow":200000,"costMicros":12500}, m
    assert "输入 1.0k（缓存 900） · 输出 40 · $0.01" in run("chat","show",chat)
    login = run("chat","new","--project",project,"--agent","claude")
    run("chat","send",login,"--question","LOGIN",status=1)
    failed = json.loads(run("chat","show",login,"--json"))[-1]
    assert failed["errorKind"] == "notLoggedIn" and failed["detail"] == "Agent is not logged in", failed
    for sig, expected in [(signal.SIGINT,"cancelled"),(signal.SIGKILL,"interrupted")]:
        child_file.unlink(missing_ok=True)
        p = subprocess.Popen([cli,"chat","send",chat,"--question","WAIT"],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        deadline = time.monotonic()+6
        while not child_file.exists() and time.monotonic()<deadline: time.sleep(.03)
        child = int(child_file.read_text())
        run("chat","send",chat,"--question","busy",status=1)
        if sig == signal.SIGKILL:
            # Losing a client leaves the run alive. Only killing the owner interrupts it.
            p.kill()
            assert json.loads(run("chat","show",chat,"--json"))[-1]["status"] == "running"
            restart_runtime()
        else:
            p.send_signal(sig)
        p.wait(timeout=5)
        assert json.loads(run("chat","show",chat,"--json"))[-1]["status"] == expected
        for attempt in range(100):
            try: os.kill(child,0)
            except ProcessLookupError: break
            time.sleep(.03)
        else: raise AssertionError("Tool survived host exit")
    run("chat","send",chat,"--question","WAIT","--timeout-seconds","1",status=124)
    # Nobody has looked at the timed-out turn yet, so the conversation needs attention.
    waiting = {s["id"]: s for s in json.loads(run("status","--json"))}
    assert waiting[chat]["attention"] == "failed" and waiting[chat]["lastStatus"] == "timedOut", waiting
    assert f"{chat}  failed" in run("chat","list")
    # Two independent clients may retry creation after losing the first response.
    def create_research(_):
        args = ["research","new","--agent","claude","--question","same","--request-id","create-1","--json"]
        p = subprocess.run([cli,*args], env=env, capture_output=True, text=True, timeout=15)
        frames = [json.loads(line) for line in p.stdout.splitlines()]
        return frames[0]["id"]
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        ids = list(pool.map(create_research, range(4)))
    assert len(set(ids)) == 1
    assert len(json.loads(run("research","list","--json"))) == 1
    assert len(json.loads(run("research","show",ids[0],"--json"))) == 1
    assert create_research(None) == ids[0]
    run("research","new","--agent","claude","--question","different","--request-id","create-1",status=1)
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
    run("chat","send",chat,"--question","DISCONNECT",status=3)

    trace = root / "rpc.log"
    env.update(LOOM_CODEX_PATH=str(fixture.with_name("codex")), LOOM_TEST_CODEX_TRACE=str(trace))
    for mode in ("missing","denied","failed"):
        restart_runtime()
        env["LOOM_TEST_CODEX_CASE"] = ""
        cid = run("chat","new","--project",project,"--agent","codex")
        run("chat","send",cid,"--question","original question")
        trace.write_text("")
        restart_runtime()
        env["LOOM_TEST_CODEX_CASE"] = mode
        events = run("chat","send",cid,"--question","follow up","--json",status=0 if mode == "missing" else 1)
        calls = [json.loads(line) for line in trace.read_text().splitlines()]
        starts = [c for c in calls if c["method"] == "turn/start"]
        assert sum(c["method"]=="thread/resume" for c in calls)==1
        # Two requests in the turn; a resumed thread has no baseline, so the requests are summed.
        usage = json.loads(run("chat","show",cid,"--json"))[0]["metrics"]["usage"]
        assert usage == {"input":2200,"cached":1600,"cacheWrite":0,"output":50,"reasoning":0,"context":1200,"contextWindow":950000}, usage
        if mode == "failed":
            last = json.loads(run("chat","show",cid,"--json"))[-1]
            assert last["errorKind"] == "agent" and last["metrics"]["usage"]["input"] == 2200, last
        if mode == "missing":
            assert "contextRebuilt" in events and len(starts)==1
            assert "original question" in starts[0]["params"]["input"][0]["text"]
            assert json.loads(run("chat","show",cid,"--json"))[-1]["status"]=="completed"
        else:
            assert all(c["method"]!="thread/start" for c in calls)
            assert len(starts)==(1 if mode=="failed" else 0)

    restart_runtime()
    env["LOOM_TEST_CODEX_CASE"] = "unauthorized"
    cid = run("chat","new","--project",project,"--agent","codex")
    run("chat","send",cid,"--question","q",status=1)
    assert json.loads(run("chat","show",cid,"--json"))[-1]["errorKind"] == "auth"
    restart_runtime()
    env["LOOM_TEST_CODEX_CASE"] = "tail"
    for agent in ("codex","claude"):
        cid = run("chat","new","--project",project,"--agent",agent)
        proc = subprocess.Popen([cli,"chat","send",cid,"--question","TAIL","--json","--timeout-seconds","4"],env=env,stdout=subprocess.PIPE,text=True)
        for line in proc.stdout:
            if json.loads(line)["type"]=="textDelta":
                proc.send_signal(signal.SIGINT)
                break
        proc.communicate(timeout=6)
        turn = json.loads(run("chat","show",cid,"--json"))[-1]
        assert proc.returncode==130 and turn["status"]=="cancelled"
        assert turn["answer"]=="first tail" and len(turn["tools"])==1, turn
    restart_runtime()
    # Review loop: project rules, undo and redo, commits, checks and automatic fixes.
    work = root/"work"
    work.mkdir()
    git_env = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null")
    def git(*args):
        return subprocess.run(["git","-C",str(work),*args],env=git_env,check=True,capture_output=True,text=True).stdout.strip()
    git("init","-q","-b","main")
    git("config","user.name","t"); git("config","user.email","t@example.invalid")
    (work/"value.txt").write_text("good\n"); (work/"staged.txt").write_text("a\n")
    git("add","."); git("commit","-qm","init")
    wp = run("project","add",str(work))
    wc = run("chat","new","--project",wp,"--agent","claude")
    def turns(): return json.loads(run("chat","show",wc,"--json"))
    assert run("chat","send",wc,"--question","PROJECT_RULES") == "none"
    (work/"CLAUDE.md").write_text("Rule one\n")
    assert "Rule one" in run("chat","send",wc,"--question","PROJECT_RULES")
    (work/"CLAUDE.md").write_text("Rule two\n")
    assert "Rule two" in run("chat","send",wc,"--question","PROJECT_RULES"), "edited rules must reach a live process"
    (work/"CLAUDE.md").unlink()
    run("chat","send",wc,"--access","auto","--question","WRITE value.txt changed")
    assert "value.txt" in run("chat","revert",wc) and (work/"value.txt").read_text() == "changed\n"
    run("chat","revert",wc,"--yes")
    assert (work/"value.txt").read_text() == "good\n" and turns()[-1]["changes"]["undone"] == 1
    run("chat","revert",wc,"--redo","--yes")
    assert (work/"value.txt").read_text() == "changed\n" and turns()[-1]["changes"]["undone"] == 0
    (work/"value.txt").write_text("mine\n")
    run("chat","revert",wc,"--yes",status=1)
    assert (work/"value.txt").read_text() == "mine\n", "later edits are kept"
    (work/"new file.txt").write_text("n\n"); (work/"staged.txt").write_text("b\n"); git("add","staged.txt")
    listed = json.loads(run("project","changes","--project",wp,"--json"))
    assert [(f["path"],f["status"]) for f in listed["files"]] == [("new file.txt","untracked"),("staged.txt","modified"),("value.txt","modified")], listed
    run("project","commit","--project",wp,"--message","two files","value.txt","new file.txt")
    assert git("show","--name-only","--format=%s") == "two files\n\nnew file.txt\nvalue.txt"
    assert git("diff","--cached","--name-only") == "staged.txt", "other staged work stays staged"
    hook = work/".git/hooks/pre-commit"
    hook.write_text("#!/bin/sh\necho 'hook says no' >&2\nexit 1\n"); hook.chmod(0o755)
    (work/"other.txt").write_text("o\n")
    refused = subprocess.run([cli,"project","commit","--project",wp,"--message","x","other.txt"],env=env,capture_output=True,text=True,timeout=15)
    assert refused.returncode == 1 and "hook says no" in refused.stderr, refused
    assert "?? other.txt" in git("status","--porcelain")
    hook.unlink()
    run("project","checks","--project",wp,"add","grep good value.txt")
    run("project","check","--project",wp,status=1)
    run("project","checks","--project",wp,"--auto","on","--rounds","2")
    def settled(count):
        for _ in range(200):
            t = turns()
            if len(t) == count and t[-1]["status"] == "completed": return t
            assert len(t) <= count, [x["question"][:40] for x in t]
            time.sleep(.05)
        raise AssertionError([x["question"][:40] for x in turns()])
    before = len(turns())
    run("chat","send",wc,"--access","auto","--question","WRITE value.txt bad")
    fixed = settled(before + 2)[-1]
    assert "grep good value.txt" in fixed["question"], fixed
    time.sleep(.6)
    assert len(turns()) == before + 2 and "good" in (work/"value.txt").read_text()
    run("project","check","--project",wp)
    (work/"hopeless").touch()
    before = len(turns())
    run("chat","send",wc,"--access","auto","--question","WRITE value.txt bad")
    settled(before + 3)
    time.sleep(.6)
    assert len(turns()) == before + 3, "stops after two fixes"
    restart_runtime()
    env["LOOM_OPENCODE_PATH"] = str(fixture.with_name("opencode"))
    run("agent","backend","opencode","run")
    assert json.loads(run("agent","doctor","opencode","--json"))["protocol"] == "ready"
    oc = run("chat","new","--agent","opencode","--model","fixture/model","--project",project)
    assert run("chat","send",oc,"--question","first") == "Chat OK"
    assert run("chat","send",oc,"--question","more") == "Resume OK"
    assert "Limit 37" in run("research","new","--agent","opencode","--model","fixture/model","--project",project,"--question","limit?")
    restart_runtime()
    env["LOOM_TEST_UNSAFE_PROFILE"] = "1"
    run("chat","send",oc,"--question","blocked",status=1)
    assert "工具权限" in json.loads(run("chat","show",oc,"--json"))[-1]["detail"]
    print("Passed: Chat, resume, idempotency, concurrency, stop, timeout, host death, Research and source navigation, undo, commits and checks")

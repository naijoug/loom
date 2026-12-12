"""Offline loomd protocol, crash boundaries, profile isolation and delivery tests."""
import concurrent.futures
import json
import os
from pathlib import Path
import signal
import socket
import sqlite3
import stat
import subprocess
import sys
import tempfile
import time
import uuid

CLI = Path(sys.argv[1]).resolve()
REPO = Path(__file__).resolve().parents[1]
PACKAGE = REPO / "src/TestSupport/RuntimeHost"
subprocess.run(["swift", "build", "--package-path", PACKAGE], check=True, stdout=subprocess.DEVNULL)
FAULT = Path(subprocess.check_output(["swift", "build", "--package-path", PACKAGE, "--show-bin-path"], text=True).strip()) / "RuntimeHost"


def wait_for(check):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        value = check()
        if value:
            return value
        time.sleep(.04)
    raise AssertionError("timed out awaiting " + check.__name__)


class Profile:
    def __init__(self, base):
        self.base = base
        self.env = dict(os.environ, LOOM_DATA_DIR=str(base), LOOM_CLAUDE_PATH=str(REPO / "src/TestSupport/Fixtures/claude"))

    def cli(self, *args, status=0):
        p = subprocess.run([CLI, *args], capture_output=True, env=self.env, text=True, timeout=20)
        assert p.returncode == status, (args, p.returncode, p.stderr)
        return p.stdout.strip()

    def info(self):
        return json.loads(self.cli("runtime", "info"))

    def stop_daemon(self):
        os.kill(int(self.info()["pid"]), signal.SIGKILL)
        wait_for(lambda: not self.connected())

    def connected(self):
        with socket.socket(socket.AF_UNIX) as sock:
            return sock.connect_ex(self.socket) == 0

    def open(self):
        sock = socket.socket(socket.AF_UNIX)
        sock.settimeout(10)
        sock.connect(self.socket)
        return sock

    def crash_daemon(self, event):
        self.stop_daemon()
        child = subprocess.Popen([FAULT, "--crash-before-publish", event], env=self.env)
        wait_for(self.connected)
        return child

    def mutation(self, method, params, *, drop_reply=False):
        with self.open() as s, s.makefile("rb") as reader:
            send(s, "hello", {"major":"1","frameLimit":str(16 << 20)})
            assert "result" in json.loads(reader.readline())
            send(s, method, params)
            if not drop_reply:
                return json.loads(reader.readline())


def send(sock, method, params):
    sock.sendall(json.dumps(dict(jsonrpc="2.0", id=1, method=method, params=params)).encode() + b"\n")


with tempfile.TemporaryDirectory(prefix="loom-p2-") as tmp:
    root = Path(tmp)
    profile = Profile(root / "data")
    project = root / "project"
    project.mkdir()
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        infos = list(pool.map(lambda _: profile.info(), range(8)))
    assert len({x["pid"] for x in infos}) == 1
    runtime = infos[0]["profile"]
    profile.socket = infos[0]["socket"]
    assert stat.S_IMODE(os.stat(profile.socket).st_mode) == 0o600
    database = Path(runtime) / "runtime.sqlite"
    alternate = Profile(root / "other")
    assert alternate.info()["pid"] != infos[0]["pid"]
    with profile.open() as s, s.makefile("rb") as reader:
        send(s, "hello", {"major":"999","frameLimit":"4096"})
        assert "Incompatible" in json.loads(reader.readline())["error"]["message"]
        assert reader.readline() == b""
    with profile.open() as s, s.makefile("rb") as reader:
        send(s, "project.add", {"path":str(project),"request":"unnegotiated"})
        assert "error" in json.loads(reader.readline())
    assert profile.cli("project","list","--json") == "[]"
    project_id = profile.cli("project","add",project)
    assert alternate.cli("project","list","--json") == "[]"

    args = dict(kind="chat", project=project_id, agent="claude", request="lost-reply")
    profile.mutation("conversation.new", args, drop_reply=True)
    chat = profile.mutation("conversation.new",args)["result"]["id"]
    assert [c["id"] for c in json.loads(profile.cli("chat","list","--json"))] == [chat]
    assert "error" in profile.mutation("conversation.new",dict(args,model="different"))

    def start(question, **extra):
        params = dict(conversation=chat, question=question, request=str(uuid.uuid4()), **extra)
        return profile.mutation("run.start", params), params

    # Fail inside the admission transaction, retry exactly the same request after recovery.
    profile.stop_daemon()
    with sqlite3.connect(database) as sql:
        sql.execute("CREATE TRIGGER inject_failure AFTER INSERT ON turns BEGIN SELECT RAISE(ABORT,'injected write failure'); END")
    profile.info()
    rejected, command = start("before write")
    assert "error" in rejected and not json.loads(profile.cli("chat","show",chat,"--json"))
    profile.stop_daemon()
    with sqlite3.connect(database) as sql:
        assert not sql.execute("SELECT 1 FROM receipts WHERE method='run.start'").fetchone()
        sql.execute("DROP TRIGGER inject_failure")
    profile.info()
    run = profile.mutation("run.start",command)["result"]
    profile.cli("run","watch",run)

    child = profile.crash_daemon("textDelta")
    result, command = start("preserve committed text")
    run = result["result"]
    assert child.wait(timeout=10) == 76
    # No subscriber received that broadcast. Recovery must still replay it once.
    stream = [json.loads(x) for x in profile.cli("run","watch",run,"--json").splitlines()]
    assert [x["seq"] for x in stream] == list(range(1,len(stream)+1))
    events = [x["event"] for x in stream]
    assert "".join(e["value"] for e in events if e["type"]=="textDelta")
    assert [e["value"] for e in events if e["type"]=="finished"] == ["interrupted"]
    assert profile.mutation("run.start",command)["result"] == run
    assert [json.loads(x) for x in profile.cli("run","watch",run,"--after-seq","2","--json").splitlines()] == stream[2:]

    result, _ = start("APPROVAL", write="1", interactive="1")
    approval_run = result["result"]
    permit = json.loads(wait_for(lambda: profile.cli("permit","list","--json")))["id"]
    # Disable applies to new work. The in-flight attempt still takes its original decision.
    save = dict(agent="claude", enabled="0", request=str(uuid.uuid4()))
    assert profile.mutation("agent.save",save)["result"]
    profile.cli("run","stop",run)  # An older attempt must not cancel the current one.
    def answer(allow):
        return profile.mutation("permit.answer", dict(id=permit,allow=allow,request=str(uuid.uuid4())))["result"]
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        decisions = list(pool.map(answer,["1","0"]))
    assert sorted(decisions) == ["accepted","conflict"], decisions
    profile.cli("run","watch",approval_run)
    assert json.loads(profile.cli("chat","show",chat,"--json"))[-1]["status"]=="completed"
    assert "disabled" in start("while disabled")[0]["error"]["message"]
    assert profile.mutation("agent.save",dict(save,enabled="1",request=str(uuid.uuid4())))["result"]

    child = profile.crash_daemon("approved")
    result, command = start("APPROVAL", write="1", interactive="1")
    run = result["result"]
    permission = wait_for(lambda: profile.cli("permit","list","--json"))
    permit = json.loads(permission)["id"]
    result = profile.cli("permit","allow",permit)
    assert result == "accepted" and child.wait(timeout=10) == 76
    assert profile.cli("permit","list") == ""
    assert profile.mutation("run.start",command)["result"] == run
    assert json.loads(profile.cli("chat","show",chat,"--json"))[-1]["status"] == "interrupted"
    assert profile.cli("permit","allow",permit) == "alreadyAnswered"
    assert profile.cli("permit","deny",permit,status=1) == "conflict"
    with sqlite3.connect("file:" + str(database) + "?mode=ro", uri=True) as sql:
        assert sql.execute("SELECT COUNT(*) FROM journal WHERE run=? AND type='approval' AND value LIKE '%delivered · allow'",(run,)).fetchone()[0] == 1
    print("Passed cold start, UID-local socket, protocol mismatch, profile isolation, lost reply, write rollback, replay and post-delivery crash")

    # Exercise Chat's one-shot retry through the real daemon and offline Claude peer.
    retry_profile = Profile(root / "retry")
    retry_profile.env["LOOM_TEST_CHILD"] = str(root / "retry-child")
    retry_profile.socket = retry_profile.info()["socket"]
    retry_project = retry_profile.cli("project", "add", project)
    retry_chat = retry_profile.cli("chat", "new", "--project", retry_project, "--agent", "claude")
    retry_profile.cli("chat", "send", retry_chat, "--question", "RETRY", status=1)
    original = json.loads(retry_profile.cli("chat", "show", retry_chat, "--json"))[-1]
    assert original["status"] == "failed"
    retry = dict(conversation=retry_chat, question="RETRY", retry=original["id"], access="ask",
                 interactive="1", request=str(uuid.uuid4()))
    assert "error" in retry_profile.mutation("run.start", dict(retry, question="changed"))
    retry.update(expectedModel="", nextModel="opus")
    retry_profile.mutation("run.start", retry, drop_reply=True)
    retried = retry_profile.mutation("run.start", retry)["result"]
    retry_profile.cli("run", "watch", retried)
    assert retry_profile.mutation("run.start", retry)["result"] == retried
    assert "error" in retry_profile.mutation("run.start", dict(retry, request=str(uuid.uuid4())))
    history = json.loads(retry_profile.cli("chat", "show", retry_chat, "--json"))
    assert [t["status"] for t in history] == ["failed", "completed"], history
    assert history[0] == original and history[1]["id"] == retried
    assert history[1]["attempt"]["retryOf"] == original["id"]
    assert history[1]["attempt"]["requestedModel"] == "opus"
    assert "error" in retry_profile.mutation("run.start", dict(retry, nextModel="sonnet"))
    print("Passed Chat retry after lost reply, request deduplication and stale retry rejection")

    def check_model(answer, changed, **params):
        change = dict(conversation=retry_chat, question="CHECK_MODEL", access="ask",
                      interactive="1", request=str(uuid.uuid4()), **params)
        run = retry_profile.mutation("run.start", change)["result"]
        retry_profile.cli("run", "watch", run)
        turn = json.loads(retry_profile.cli("chat", "show", retry_chat, "--json"))[-1]
        assert turn["answer"] == answer, turn
        assert turn["attempt"]["modelChanged"] == changed
        assert turn["attempt"]["reportedModel"] == "actual-" + answer.split()[0]

    check_model("opus resume direct", False)
    check_model("sonnet fresh replay", True, expectedModel="opus", nextModel="sonnet")
    check_model("sonnet resume direct", False, expectedModel="sonnet", nextModel="sonnet")
    check_model("default fresh replay", True, expectedModel="sonnet", nextModel="")
    print("Passed live model change, bounded replay, native resume and default restoration")

    start_timeline = dict(conversation=retry_chat, question="TIMELINE", request=str(uuid.uuid4()))
    run = retry_profile.mutation("run.start", start_timeline)["result"]
    retry_profile.cli("run", "watch", run)
    def snapshot():
        return retry_profile.mutation("turn.snapshot", {"id": run})["result"]["snapshot"]
    saved = snapshot()
    assert saved["turn"]["answer"] == "准备检查项目。\n同时读取源文件。\n检查结束。", saved
    assert len(saved["turn"]["tools"]) == 5
    markers = saved["markers"]
    assert [x["tool"]["state"] for x in markers] == ["succeeded", "failed"], markers
    assert markers[0]["tool"]["target"] == "swift test" and markers[0]["tool"]["output"] == "Tests passed"
    assert markers[1]["tool"]["target"] == "Sources/Example.swift"
    assert markers[0]["offset"] == len("准备检查项目。\n".encode())
    assert markers[1]["offset"] == len("准备检查项目。\n同时读取源文件。\n".encode())
    args = dict(id=run, afterSeq="0")
    plain = retry_profile.mutation("run.subscribe", args)["result"]["events"]
    rich = retry_profile.mutation("run.subscribe", dict(args, details="1"))["result"]["events"]
    assert not any("tool" in e for e in plain)
    assert sum("tool" in e for e in rich) == 5 and rich[-1]["seq"] == saved["highSeq"]
    assert "private fixture output" not in json.dumps(rich)
    recent = retry_profile.mutation("turn.recent", dict(id=retry_chat,limit="2"))["result"]
    assert len(recent["snapshots"]) == 2 and recent["snapshots"][-1] == saved
    previous = retry_profile.mutation("turn.recent",dict(id=retry_chat,before=recent["older"]))["result"]
    exported = json.loads(retry_profile.cli("chat","show",retry_chat,"--json"))
    assert [s["turn"] for s in previous["snapshots"] + recent["snapshots"]] == exported
    retry_profile.stop_daemon()
    retry_profile.socket = retry_profile.info()["socket"]
    assert snapshot() == saved
    print("Passed ordered timeline, reverse completion, restart, paged history and legacy projection")

    if "--ui" in sys.argv[2:]:
        # Drive the actual SwiftUI app under XCTest; this process is the separate CLI client.
        env = dict(os.environ, TEST_RUNNER_LOOM_P2_UI_PROFILE=str(profile.base),
                   TEST_RUNNER_LOOM_P2_UI_CHAT=chat)
        xctest = subprocess.Popen(["xcodebuild","-quiet","-project","src/macOS/LoomDesktop.xcodeproj","-scheme","Loom",
            "-destination","platform=macOS","-derivedDataPath",".build/desktop","-parallel-testing-enabled","NO",
            "-only-testing:LoomUITests/WorkspaceTests/testDetachedApprovalSurvivesAppExitAndReopen","test"],env=env)
        try:
            deadline = time.monotonic()+100
            while time.monotonic()<deadline and xctest.poll() is None:
                pending = profile.cli("permit","list","--json")
                if pending:
                    break
                time.sleep(.25)
            assert pending, "Window did not start the expected approval"
            permission = json.loads(pending)
            def window_closed():
                procs = subprocess.check_output(["ps","-ww","-axo","command="],text=True)
                return not any(".app/Contents/MacOS/Loom --loom-p2-ui="+chat in line for line in procs.splitlines())
            wait_for(window_closed)
            assert profile.cli("permit","allow",permission["id"]) == "accepted"
            events = [json.loads(x)["event"] for x in profile.cli("run","watch",permission["runID"],"--json").splitlines()]
            assert "".join(e["value"] for e in events if e["type"]=="textDelta") == "approved"
            assert events[-1]["value"] == "completed"
            assert xctest.wait(timeout=50) == 0
            print("Passed: window closed, CLI approved and read the same run, reopened window displayed its committed answer")
        finally:
            if xctest.poll() is None: xctest.terminate(); xctest.wait()

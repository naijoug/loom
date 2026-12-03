"""Real Claude CLI against synthetic user and host endpoints. No real model credentials required."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading

cli = str(Path(sys.argv[1]).resolve())
claude = shutil.which("claude")
assert claude, "Install Claude Code to run this optional check"
class Messages(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def log_request(self,*args): self.server.hits += 1
    def do_POST(self):
        j = json.loads(self.rfile.read(int(self.headers.get("Content-Length",0))))
        key = self.headers.get("Authorization","").removeprefix("Bearer ") or self.headers.get("x-api-key")
        if key != self.server.expected or self.server.reject:
            self.send_response(403);self.end_headers()
            self.wfile.write(b'{"type":"error","error":{"type":"permission_error","message":"model access denied"}}')
            return
        self.send_response(200)
        message=dict(id="msg_p0",type="message",role="assistant",model=j.get("model","test"),
                     content=[],stop_reason=None,stop_sequence=None,usage=dict(input_tokens=1,output_tokens=1))
        if "/count_tokens" in self.path:
            self.end_headers();self.wfile.write(b'{"input_tokens":1}');return
        if not j.get("stream"):
            self.end_headers();message.update(content=[dict(type="text",text="OK")],stop_reason="end_turn")
            self.wfile.write(json.dumps(message).encode());return
        self.send_header("Content-Type","text/event-stream");self.end_headers()
        for event in [dict(type="message_start",message=message),dict(type="content_block_start",index=0,content_block=dict(type="text",text="")),
                      dict(type="content_block_delta",index=0,delta=dict(type="text_delta",text="OK")),dict(type="content_block_stop",index=0),
                      dict(type="message_delta",delta=dict(stop_reason="end_turn",stop_sequence=None),usage=dict(output_tokens=1)),dict(type="message_stop")]:
            self.wfile.write(f"event: {event['type']}\ndata: {json.dumps(event)}\n\n".encode())

def endpoint(key):
    server=ThreadingHTTPServer(("127.0.0.1",0),Messages)
    server.expected=key;server.hits=0;server.reject=False
    threading.Thread(target=server.serve_forever,daemon=True).start()
    return server, f"http://127.0.0.1:{server.server_port}"

good, user_url = endpoint("loom-user-fixture")
wrong, host_url = endpoint("loom-host-fixture")
try:
    with tempfile.TemporaryDirectory() as tmp:
        env=dict(os.environ,ANTHROPIC_BASE_URL=host_url,ANTHROPIC_AUTH_TOKEN="loom-host-fixture",CLAUDECODE="1",
                 LOOM_DATA_DIR=tmp,LOOM_P0_GOOD_ENDPOINT=user_url,LOOM_P0_CLAUDE=claude)
        subprocess.run(["swift","test","--filter","ShellEnvironmentTests/testMockGatewaysUsingInstalledClaude"],env=env,check=True,
                       timeout=90)
        assert good.hits>0 and wrong.hits==0,(good.hits,wrong.hits)
        for k in ("ANTHROPIC_AUTH_TOKEN","CLAUDE_CODE_OAUTH_TOKEN","CLAUDE_CONFIG_DIR","CLAUDECODE"):env.pop(k,None)
        env.update(ANTHROPIC_BASE_URL=user_url,ANTHROPIC_API_KEY="loom-user-fixture",CLAUDE_CONFIG_DIR=tmp)
        for rejected in [False,True]:
            good.reject=rejected
            p=subprocess.run([cli,"agent","doctor","claude","--test-model","--terminal-env","--json"],env=env,capture_output=True,text=True,timeout=80)
            report=json.loads(p.stdout)
            assert report["protocol"]=="ready" and report["modelAccess"]==("failed" if rejected else "verified"),report
            assert p.returncode==int(rejected)
        assert wrong.hits==0
        print("Two gateways passed: user settings, terminal opt-in and denied model; host endpoint received zero requests")
finally:
    good.shutdown();wrong.shutdown()

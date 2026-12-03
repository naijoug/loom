"""Real Claude CLI against synthetic user and host endpoints. No real model credentials required."""
from claude_gateway import endpoint
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

cli = str(Path(sys.argv[1]).resolve())
claude = shutil.which("claude")
assert claude, "Install Claude Code to run this optional check"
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

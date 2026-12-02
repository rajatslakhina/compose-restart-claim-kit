#!/usr/bin/env python3
"""Runtime oracle for restart policies (Docker Compose 2.32.4, Engine 27.4, alpine:3.20).
Unique project per case (crk-r-<n>), `down` in a finally block, leftover check at the end."""
import json, subprocess, sys, os, tempfile, time

def svc(restart="", deploy="", cmd='["sh", "-c", "sleep 1; exit 1"]'):
    y = "services:\n  app:\n    image: alpine:3.20\n    pull_policy: never\n    init: true\n"
    y += f"    command: {cmd}\n"
    if restart: y += f"    restart: {restart}\n"
    if deploy: y += "    deploy:\n      restart_policy:\n" + "".join(f"        {l}\n" for l in deploy.split(";"))
    return y

LONG = '["sh", "-c", "trap \'exit 0\' TERM; while true; do sleep 1; done"]'
FAIL_NOW = '["sh", "-c", "exit 1"]'
EXIT0 = '["sh", "-c", "sleep 1; exit 0"]'

def run(args, cwd, timeout=120):
    p = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=timeout)
    return p.returncode, (p.stdout + p.stderr).strip()

def state(project, cwd):
    ids = run(["docker", "compose", "-p", project, "ps", "-a", "-q"], cwd)[1].split()
    out = []
    for cid in ids:
        j = json.loads(run(["docker", "inspect", cid], cwd)[1])[0]
        out.append({"name": j["Name"], "status": j["State"]["Status"], "exit": j["State"]["ExitCode"],
                    "restarts": j["RestartCount"], "policy": j["HostConfig"]["RestartPolicy"]})
    return out

def up(p, d): return run(["docker", "compose", "-p", p, "up", "-d"], d)

CASES = [
    ("always-exit0", svc("always", cmd=EXIT0), [("up",), ("sleep", 8), ("state",)]),
    ("on-failure-exit0", svc("on-failure", cmd=EXIT0), [("up",), ("sleep", 8), ("state",)]),
    ("on-failure-exit1", svc("on-failure"), [("up",), ("sleep", 8), ("state",)]),
    ("on-failure-2-exit1", svc("on-failure:2"), [("up",), ("sleep", 15), ("state",)]),
    ("unless-stopped-exit0", svc("unless-stopped", cmd=EXIT0), [("up",), ("sleep", 8), ("state",)]),
    ("no-exit1", svc('"no"'), [("up",), ("sleep", 8), ("state",)]),
    ("always-compose-stop", svc("always", cmd=LONG), [("up",), ("sleep", 2), ("compose", "stop"), ("sleep", 6), ("state",)]),
    ("unless-stopped-compose-stop", svc("unless-stopped", cmd=LONG), [("up",), ("sleep", 2), ("compose", "stop"), ("sleep", 6), ("state",)]),
    ("always-docker-kill", svc("always", cmd=LONG), [("up",), ("sleep", 2), ("dockerkill", "KILL"), ("sleep", 6), ("state",)]),
    ("always-compose-kill", svc("always", cmd=LONG), [("up",), ("sleep", 2), ("compose", "kill"), ("sleep", 6), ("state",)]),
    ("on-failure-docker-kill", svc("on-failure", cmd=LONG), [("up",), ("sleep", 2), ("dockerkill", "KILL"), ("sleep", 6), ("state",)]),
    ("always-stop-then-up", svc("always", cmd=LONG), [("up",), ("sleep", 2), ("compose", "stop"), ("up",), ("sleep", 2), ("state",)]),
    ("always-run-detached", svc("always"), [("compose", "run", "-d", "app"), ("sleep", 8), ("state",)]),
    ("deploy-on-failure-max2", svc(deploy="condition: on-failure;max_attempts: 2"), [("up",), ("sleep", 15), ("state",)]),
    ("deploy-any-exit0", svc(deploy="condition: any", cmd=EXIT0), [("up",), ("sleep", 8), ("state",)]),
    ("deploy-delay-10s", svc(deploy="condition: on-failure;delay: 10s", cmd=FAIL_NOW), [("up",), ("sleep", 7), ("state",)]),
    ("backoff-on-failure", svc("on-failure", cmd=FAIL_NOW), [("up",), ("sleep", 3), ("state",), ("sleep", 4), ("state",), ("sleep", 8), ("state",)]),
    ("always-exit-immediately", svc("always", cmd=FAIL_NOW), [("up",), ("sleep", 8), ("state",)]),
    ("restart-overridden-by-deploy", svc("always", deploy="condition: none", cmd=EXIT0), [("up",), ("sleep", 8), ("state",)]),
]

results = []
for i, (name, yaml, steps) in enumerate(CASES):
    p = f"crk-r-{i:02d}"
    d = tempfile.mkdtemp(prefix=f"{p}-", dir=sys.argv[1])
    open(os.path.join(d, "compose.yaml"), "w").write(yaml)
    r = {"case": name, "yaml": yaml, "obs": []}
    t0 = time.time()
    try:
        for s in steps:
            if s[0] == "up": c, o = up(p, d); r["obs"].append(["up", c, o[-200:]])
            elif s[0] == "sleep": time.sleep(s[1])
            elif s[0] == "state": r["obs"].append(["state", round(time.time() - t0, 1), state(p, d)])
            elif s[0] == "compose": c, o = run(["docker", "compose", "-p", p] + list(s[1:]), d); r["obs"].append([" ".join(s[1:]), c, o[-200:]])
            elif s[0] == "dockerkill":
                cid = run(["docker", "compose", "-p", p, "ps", "-q"], d)[1].split()[0]
                c, o = run(["docker", "kill", "-s", s[1], cid], d); r["obs"].append(["docker kill " + s[1], c])
    finally:
        run(["docker", "compose", "-p", p, "down", "-t", "1", "--remove-orphans"], d)
    results.append(r)
    print(json.dumps(r), flush=True)

print("LEFTOVER:", repr(run(["docker", "ps", "-a", "-q", "--filter", "name=crk-r-"], ".")[1]))
json.dump(results, open(os.path.join(sys.argv[1], "runtime.json"), "w"), indent=1)

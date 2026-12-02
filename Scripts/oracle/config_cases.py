#!/usr/bin/env python3
"""Config + create oracle for service-level restart and deploy.restart_policy (Docker Compose 2.32.4).
Each case: `docker compose config --format json`, then `docker compose create` and `docker inspect` RestartPolicy.
Unique project per case (crk-c-<n>); containers removed in a finally block."""
import json, subprocess, sys, os, tempfile

BASE = "services:\n  app:\n    image: alpine:3.20\n    pull_policy: never\n    command: [\"true\"]\n"
CASES = [
    ("no-unquoted", "    restart: no\n"),
    ("no-quoted", "    restart: \"no\"\n"),
    ("always", "    restart: always\n"),
    ("unless-stopped", "    restart: unless-stopped\n"),
    ("on-failure", "    restart: on-failure\n"),
    ("on-failure-3", "    restart: on-failure:3\n"),
    ("on-failure-3-quoted", "    restart: \"on-failure:3\"\n"),
    ("on-failure-0", "    restart: on-failure:0\n"),
    ("on-failure-neg", "    restart: on-failure:-1\n"),
    ("on-failure-abc", "    restart: on-failure:abc\n"),
    ("always-3", "    restart: always:3\n"),
    ("unless-stopped-2", "    restart: unless-stopped:2\n"),
    ("sometimes", "    restart: sometimes\n"),
    ("Always-case", "    restart: Always\n"),
    ("true-bool", "    restart: true\n"),
    ("false-bool", "    restart: false\n"),
    ("number", "    restart: 3\n"),
    ("empty", "    restart: \"\"\n"),
    ("list", "    restart: [always]\n"),
    ("on-failure-space", "    restart: on-failure: 3\n"),
    ("deploy-on-failure-3", "    deploy:\n      restart_policy:\n        condition: on-failure\n        max_attempts: 3\n"),
    ("deploy-any", "    deploy:\n      restart_policy:\n        condition: any\n"),
    ("deploy-none", "    deploy:\n      restart_policy:\n        condition: none\n"),
    ("deploy-always", "    deploy:\n      restart_policy:\n        condition: always\n"),
    ("deploy-unless-stopped", "    deploy:\n      restart_policy:\n        condition: unless-stopped\n"),
    ("deploy-no-condition", "    deploy:\n      restart_policy:\n        max_attempts: 2\n"),
    ("deploy-delay-window", "    deploy:\n      restart_policy:\n        condition: on-failure\n        delay: 5s\n        window: 30s\n"),
    ("deploy-max-string", "    deploy:\n      restart_policy:\n        condition: on-failure\n        max_attempts: three\n"),
    ("deploy-bad-key", "    deploy:\n      restart_policy:\n        condition: on-failure\n        retries: 3\n"),
    ("both-always-none", "    restart: always\n    deploy:\n      restart_policy:\n        condition: none\n"),
    ("both-no-any", "    restart: \"no\"\n    deploy:\n      restart_policy:\n        condition: any\n"),
    ("both-onfail5-max2", "    restart: on-failure:5\n    deploy:\n      restart_policy:\n        condition: on-failure\n        max_attempts: 2\n"),
    ("deploy-max-0", "    deploy:\n      restart_policy:\n        condition: on-failure\n        max_attempts: 0\n"),
    ("version2-no", "    restart: no\n", "version: \"2\"\n"),
    ("unset", ""),
    ("deploy-sometimes", "    deploy:\n      restart_policy:\n        condition: sometimes\n"),
    ("deploy-on_failure", "    deploy:\n      restart_policy:\n        condition: on_failure\n"),
    ("deploy-any-max2", "    deploy:\n      restart_policy:\n        condition: any\n        max_attempts: 2\n"),
    ("restart-yes", "    restart: yes\n"),
    ("restart-quoted-true", "    restart: \"true\"\n"),
    ("deploy-delay-only", "    deploy:\n      restart_policy:\n        delay: 2s\n"),
]

def run(args, cwd):
    p = subprocess.run(args, cwd=cwd, capture_output=True, text=True, timeout=120)
    return p.returncode, (p.stdout + p.stderr).strip()

results = []
for i, case in enumerate(CASES):
    name, extra = case[0], case[1]
    prefix = case[2] if len(case) > 2 else ""
    project = f"crk-c-{i:02d}"
    d = tempfile.mkdtemp(prefix=f"{project}-", dir=sys.argv[1])
    with open(os.path.join(d, "compose.yaml"), "w") as f:
        f.write(prefix + BASE + extra)
    r = {"case": name, "yaml": extra}
    try:
        code, out = run(["docker", "compose", "-p", project, "config", "--format", "json"], d)
        r["config_ok"] = code == 0
        if code == 0:
            svc = json.JSONDecoder().raw_decode(out[out.index("{"):])[0]["services"]["app"]
            r["config_restart"] = svc.get("restart")
            r["config_deploy"] = svc.get("deploy")
        else:
            r["config_error"] = out[-400:]
        code, out = run(["docker", "compose", "-p", project, "create"], d)
        r["create_ok"] = code == 0
        r["warned"] = "level=warning" in out or "WARN" in out
        if code == 0:
            cid = run(["docker", "compose", "-p", project, "ps", "-a", "-q"], d)[1].split()[0]
            r["inspect"] = json.loads(run(["docker", "inspect", "-f", "{{json .HostConfig.RestartPolicy}}", cid], d)[1])
        else:
            r["create_error"] = out[-400:]
    finally:
        run(["docker", "compose", "-p", project, "down", "-v", "--remove-orphans"], d)
    results.append(r)
    print(json.dumps(r), flush=True)

left = run(["docker", "ps", "-a", "--filter", "name=crk-c-", "-q"], ".")[1]
print("LEFTOVER:", repr(left))
json.dump(results, open(os.path.join(sys.argv[1], "config.json"), "w"), indent=1)

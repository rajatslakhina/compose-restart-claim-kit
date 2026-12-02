import ComposeRestartClaimKit

let question = """
Which of these containers come back on their own, and when?

```yaml
services:
  web:
    image: nginx:1.27
    restart: always
  worker:
    build: .
    restart: on-failure:5
  api:
    build: .
    restart: unless-stopped
  report:
    build: .
    command: ["./nightly-report.sh"]
    restart: always
    deploy:
      restart_policy:
        condition: on-failure
```
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1 (common mistakes)", """
    `worker` comes back when it exits with code 0, up to five times. If you stop `web` with `docker stop`, \
    `restart: always` brings it back right away. `report` restarts every night after its script finishes, because \
    `restart: always` takes precedence over `deploy.restart_policy`. With `restart: unless-stopped`, a container \
    you stopped with `docker stop` comes back when the Docker daemon restarts.
    """),
    ("Answer 2 (rewrite)", """
    `worker` is restarted when it crashes, at most five times, and stays stopped after a clean exit. `web` stays \
    stopped after `docker stop` until you start it again. `report` uses `deploy.restart_policy`, which wins over \
    `restart: always`, so it stays stopped once its script exits with code 0. `api` comes back after a reboot, but \
    with `restart: unless-stopped` a container you stopped manually stays stopped even after a reboot.
    """),
    ("Answer 3 (a file of its own)", """
    Cap the retries on `web` too. `docker compose config` will catch a typo in the restart policy, so run it first:

    ```yaml
    services:
      web:
        image: nginx:1.27
        restart: always:3
      worker:
        build: .
        restart: on-failure:abc
    ```

    In a crash loop Docker restarts the container in a tight loop without any delay.
    """),
    ("Answer 4 (deploy and quoting)", """
    `deploy.restart_policy` is ignored by `docker compose up`; it only works in Swarm. Also, YAML reads an \
    unquoted `restart: no` as false, so compose refuses it.
    """)
]

let checker = RestartClaimChecker()
print("ComposeRestartClaimKit demo: what an answer says about restart policies, checked against the file")
print("")
for (title, text) in answers {
    let report = checker.check(text, context: question)
    print("\(title): \(report.summary)")
    for finding in report.findings {
        let mark = finding.severity == .holds ? "ok   " : finding.severity == .caution ? "check" : "WRONG"
        switch finding.claim.kind {
        case let .rule(rule, affirmed):
            print("  \(mark) rule \(rule.rawValue) stated \(affirmed ? "true" : "false")")
        case let .behaviour(service, event, stated, _, policy):
            print("  \(mark) `\(service)` (\(policy.name.rawValue)) \(stated ? "restarts" : "stays stopped") "
                + "on \(event.rawValue)")
        case let .problem(problem):
            print("  \(mark) \(problem.problem.rawValue): \(problem.detail)")
        }
    }
    for correction in report.corrections {
        print("    -> \(correction)")
    }
    print("")
}

let ledger = RestartLedger()
_ = await ledger.review(answers[0].text, context: question)
let again = await ledger.review("Again: `worker` comes back when it exits with code 0.")
let stats = await ledger.statistics
print("Ledger: \(stats.reviews) reviews, \(stats.claims) claims, \(stats.flagged) flagged, "
    + "\(again.repeatedCount) repeated in the follow-up")

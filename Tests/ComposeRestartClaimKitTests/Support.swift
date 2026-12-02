@testable import ComposeRestartClaimKit

/// The question most tests ask, with the file the claims are judged against.
let fileQuestion = """
How do these restart settings behave?

```yaml
services:
  web:
    image: nginx
    restart: always
  worker:
    image: example/worker
    restart: on-failure
  job:
    image: example/job
    restart: "no"
  api:
    image: example/api
    restart: unless-stopped
  batch:
    image: example/batch
    restart: always
    deploy:
      restart_policy:
        condition: on-failure
        max_attempts: 3
```
"""

let checker = RestartClaimChecker()

func kinds(_ text: String, context: String = fileQuestion) -> [RestartClaim.Kind] {
    checker.claims(in: text, context: context).map(\.kind)
}

func verdict(_ text: String, context: String = fileQuestion) -> RestartReport.Verdict {
    checker.check(text, context: context).verdict
}

func rules(_ text: String, context: String = fileQuestion) -> [RestartRule: Bool] {
    var found: [RestartRule: Bool] = [:]
    for case let .rule(rule, affirmed) in kinds(text, context: context) { found[rule] = affirmed }
    return found
}

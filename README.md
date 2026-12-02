# ComposeRestartClaimKit

Ask a model about compose restart policies and the mistakes are specific. "With `restart: on-failure`, Docker restarts
the container even when it exits with code 0": `on-failure` acts only on a non-zero exit code. "If you stop it with
`docker stop`, `restart: always` brings it back right away": a manual stop is left alone. "If both are set, `restart:`
takes precedence over `deploy.restart_policy`": compose uses `deploy.restart_policy`, without a warning. "`docker
compose config` will catch a typo in the restart policy": it passes `always:3` and `sometimes`, and only `docker
compose up` fails. Ask for a file and you may get `restart: always:3`, which makes `up` fail, or `restart:
on-failure:abc`, which compose accepts and retries without a limit.

ComposeRestartClaimKit reads what an answer says about restart policies (`no`, `always`, `on-failure[:N]`,
`unless-stopped`, `deploy.restart_policy`) and checks it against what Docker Compose 2.32.4 and Engine 27.4 do.
Where the conversation shows a compose file, it also checks what the answer says one service of that file does after
an exit, a crash, a manual stop or a daemon restart, against the policy that service really gets. It is part of an
ecosystem of Swift packages around
[ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway): the gateway gets the answer,
this kit says which parts of it are wrong and what is true instead.

![Architecture](Screenshots/architecture.svg)

## What it checks

**Statements** (12 pairs; never where the Docker docs and the tools disagree):

| Wrong as stated | What Docker does |
|---|---|
| `on-failure` restarts a container that exits with code 0 | Only a non-zero exit code; exit 0 stays stopped |
| `always` / `unless-stopped` restart only on a crash | Whatever the exit code, 0 included |
| A policy brings back a container stopped with `docker stop`, `docker compose stop` or `docker kill` right away (or after `down`) | A manual stop is left alone until the daemon restarts or someone starts it (`docker kill`: engine only, the docs say "manually stopped") |
| `unless-stopped` brings back a container you stopped once the daemon or host restarts | It stays stopped; that is the difference from `always` (docs) |
| `always:5` / `unless-stopped:5` take a retry limit | Only `on-failure` does; `up` fails ("maximum retry count can only be used with 'on-failure'") |
| A crashing container restarts in a tight loop, with no delay | The delay doubles from 100 ms up to one minute |
| `docker compose config` catches an invalid policy | It passes it; `up` fails ("invalid restart policy: unknown policy ...") |
| `deploy.restart_policy` is ignored outside Swarm | A caveat: Compose v2 applies `condition` and `max_attempts`; docker-compose 1.x ignored it |
| `restart:` wins over `deploy.restart_policy` | `deploy.restart_policy` wins, silently |
| Unquoted `restart: no` is read as `false` and refused | A caveat: Compose v2 reads the string `no`; docker-compose 1.x refused it |
| `always` and `unless-stopped` are the same | They differ after a daemon restart (docs) |
| Containers restart by default | The default is `no` |

**What a service of the file does**: "`worker` comes back when it exits with code 0" is checked against `worker`'s
policy (`on-failure:5` in the file: wrong). The policy is the one the engine applies: `deploy.restart_policy` when it
has a `condition`, else `restart:`, else `no`. Events: a non-zero exit or crash, exit 0, a manual stop, a daemon or
host restart, and a manual stop followed by one. `on-failure` after a daemon restart is not judged (see below).

**File problems** in the answer's own compose file (a problem the question's file already has is quoted, not
flagged), each settled with `docker compose config` and `docker compose create`:

| In the file | What compose does |
|---|---|
| `restart: sometimes`, `Always`, `yes`, `"true"`, `condition: on_failure` | `config` passes; `up` fails: "unknown policy" |
| `restart: always:3`, `unless-stopped:2`, `max_attempts` with `condition: any` or without a condition | `up` fails: "maximum retry count can only be used with 'on-failure'" |
| `restart: on-failure:-1` | `up` fails: "maximum retry count cannot be negative" |
| `restart: on-failure:abc` | Accepted; retried without a limit |
| `restart: true`, `restart: 3`, `restart: [always]` | `config` refuses: "restart must be a string" (unquoted `no` is fine) |
| A key under `deploy.restart_policy` other than `condition`/`delay`/`max_attempts`/`window` | "Additional property ... is not allowed" |
| `max_attempts: three` | Refused |
| `restart:` and `deploy.restart_policy` saying different things | A caution: `deploy.restart_policy` wins (not flagged when the answer explains exactly that) |

A policy the answer writes in prose ("set `restart: always:5`") is read the same way.

**Left alone on purpose.** Where the Docker docs and the tools disagree the kit says nothing: whether
`docker compose run` containers follow the service's policy (the docs imply they do; Compose 2.32.4 gives them `no`),
the default `condition` of `deploy.restart_policy` (docs: `any`; Compose 2.32.4: `no`), `delay` and `window` (the
engine ignores them), the "a policy takes effect after 10 seconds" sentence (a container that exits at once is still
restarted), and `on-failure` after a daemon restart (docs: not restarted; not checked, see below). Other kits own
"Docker restarts an unhealthy container" ([HealthcheckClaimKit](https://github.com/rajatslakhina/healthcheck-claim-kit))
and `restart: true` under `depends_on`
([ComposeDependsOnClaimKit](https://github.com/rajatslakhina/compose-depends-on-claim-kit)). One mistake, one note.

## Install

```swift
.package(url: "https://github.com/rajatslakhina/compose-restart-claim-kit.git", from: "1.0.0")
```

```swift
.product(name: "ComposeRestartClaimKit", package: "compose-restart-claim-kit")
```

No dependencies. Swift 6, macOS 13, iOS 16, tvOS 16, watchOS 9.

## Usage

```swift
import ComposeRestartClaimKit

let checker = RestartClaimChecker()
let report = checker.check(answer, context: question)   // the question carries the compose file
switch report.verdict {
case .noClaims, .verified: break
case .caution, .wrong:
    for correction in report.corrections { print(correction) }
}

// The problems compose has with a file's restart settings, without an answer around it.
let problems = checker.problems(in: yaml)   // [.retryCountNotOnFailure at line 4, ...]

// A conversation: the file carries across turns, a mistake stated again is marked as repeated.
let ledger = RestartLedger()
let first = await ledger.review(answer, context: question)
let later = await ledger.review(followUp)
```

With [ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway), check the routed
answer before showing it:

```swift
let response = try await gateway.complete(request)
let report = await ledger.review(response.text, context: request.lastUserMessage)
```

## Architecture

- `SceneReader` finds the compose file the conversation shows last (question or answer) and the problems of the
  answer's own file.
- `ProjectReader` reads `restart:` and `deploy.restart_policy` with a small YAML subset (quotes kept apart, so
  `restart: "true"` is a string and `restart: true` is not) and works out the policy the engine applies.
- `RestartClaimReader` splits prose into sentences and clauses, drops quoted text, headings, blockquotes and
  instructions, joins "restart policy" into one noun so it is not read as the verb, and joins a clause that is only a
  code span to the next ("`on-failure`: on any exit").
- `RuleCues` hold the 12 rule pairs as topic + phrase + negation; a precedence reader decides from which key comes
  first whether a clause says `restart:` or `deploy.restart_policy` wins.
- `BehaviourReader` reads claims about one service of the file and judges them against its effective policy.
- `RestartEvaluator` turns claims into findings with a correction that quotes the engine's own message, and
  `RestartLedger` (an actor) carries the file and the flagged mistakes across a conversation.

## Demo

`swift run ComposeRestartClaimDemo` checks four answers about one compose file and runs a two-turn ledger. Real
output:

![Demo output](Screenshots/demo-output.svg)

## How the rules were settled

`Scripts/oracle/` holds the oracle: `config_cases.py` (41 cases, each run through `docker compose config` and
`docker compose create`, then `docker inspect` for `HostConfig.RestartPolicy`) and `runtime_cases.py` (19 cases with
`up -d`, waits, `stop`, `kill` and `run`, reading `State` and `RestartCount`), both against Docker Compose 2.32.4 and
Engine 27.4 with `alpine:3.20`, a project per case and `down` in a `finally`. Findings that were not obvious:

- `docker compose config` passes `always:3`, `sometimes`, `Always`, `on-failure:-1` and `condition: on_failure`;
  `create` refuses them. `on-failure:abc` passes both and becomes `on-failure` with no limit.
- `deploy.restart_policy` is applied without Swarm (`any` gives `always`, `none` gives `no`) and wins over `restart:`
  with no warning; without `condition` the container gets `no`, although the docs give `any` as the default.
- `delay: 10s` changed nothing: the engine's own backoff (5 restarts in about 4 s, 7 by 9 s, 8 by 18 s) applies.
- `docker kill` and `docker compose kill` leave an `always` or `on-failure` container exited (exit 137, no restart).
- `docker compose run -d` gives the one-off container the policy `no`, although the service has `always`.
- Unquoted `restart: no` is read as the string `no`.

The daemon-restart rules rest on the Docker docs: the shared daemon ran other projects' containers, and an isolated
docker-in-docker daemon could not pull its image (no registry DNS in the VM), so no daemon was restarted.

Parity: all 41 config/create cases match the reader, and none of the override cases prints a warning
(`ParityTests`).

## Quality

![Quality gates](Screenshots/quality-gates.svg)

- Build: 0 errors, 0 warnings. Tests: 42 in 8 suites, all passing (`--no-parallel`).
- Coverage: 100.00% of lines (1668) and functions (429) on all 22 library files; regions 99.12%.
- SwiftLint 0.63.2 `--strict`: 0 violations (tool-verified).
- Blind answer sets (written by agents that saw the facts, never the code; all five are test suites):
  - Sets 1 and 2, measured before any tuning: 2 of 40 and 0 of 30 correct answers flagged, 5 of 10 wrong caught in
    each, 0 of 12 other-domain answers read. Tuned on them to 0 of 40 / 0 of 30 flagged, 10 of 10 caught.
  - Set 3, written after that: measured once at 3 of 40 correct flagged and 6 of 10 caught, with 0 of 15 neighbour
    answers read. The three false flags were structural ("non-zero exit" contains "zero exit"; a manual stop in another
    clause) and were fixed, so set 3 became a tuning set too: 0 of 40, 9 of 10.
  - Set 4, written after that and measured once: **4 of 40 correct flagged, 6 of 10 caught**, 0 of 10 neighbour
    answers read. Three false flags read "`always` brings back a container you stopped" as a manual-stop claim where
    the answer meant a daemon restart; that claim is now judged only when the clause says "right away" or names
    `down` or `unless-stopped`. After that: 0 of 40, 8 of 10.
  - Set 5, the last, written after every fix above and measured once: **3 of 40 correct flagged, 7 of 10 caught**, 0
    of 10 neighbour answers read. The three false flags were structural ("daemon startup" not read as a daemon
    restart, the precedence subject taken from the first key named, a concession read as a claim) and were fixed:
    0 of 40, 7 of 10. The three fresh sets (3, 4, 5) flagged 3, 4 and 3 of 40 correct answers (7.5-10%) and caught
    6, 6 and 7 of 10 before the fixes each led to; that is this kit's blind rate, and it is not shown to have dropped.
  - Misses that remain: "the `:3` in `on-failure:3` puts no limit on restarts" (no rule), a policy named only by a
    pronoun in another clause, and "Compose prints a warning when it overrides `restart:`" (no rule).
- Other domains: regex, npm ranges, Kubernetes `restartPolicy`, systemd `Restart=`, pm2, Erlang supervisors and Swarm
  sentences get no note.
- Cross-kit: nine sibling kits at their released versions (ComposeClaimKit, ComposeProfileClaimKit,
  HealthcheckClaimKit, ComposeCommandClaimKit, ComposeVolumeClaimKit, ComposeSecretClaimKit, ComposeMergeClaimKit,
  YAMLClaimKit, ComposeDependsOnClaimKit) flag none of the 44 wrong answers this kit catches, and this kit reads none of
  the 35 neighbour answers (healthchecks, `restart: true`, `docker compose restart`). Two sibling notes fall on correct
  answers of these sets: YAMLClaimKit 1.0.0 cautions "Compose v2 reads unquoted `restart: no` as the string" (4
  answers), ComposeVolumeClaimKit one answer about the writable layer surviving a restart.
- Linux (`swift:6.0`): builds, all tests pass, demo output md5-identical to macOS.

## Limits

- No rule yet for "Compose prints a warning when it overrides `restart:`" or "the `:N` puts no limit on restarts".
- A clause that names its policy only by a pronoun ("it skips the restart when the exit code is 0") is not read.
- "`always` brings back a container you stopped" is judged only when the clause says it happens right away (or
  after `down`): after a daemon restart it holds. The same goes for a service of the file.
- Claims about Swarm services (`docker service`, `docker stack`) are not read, except whether `deploy.restart_policy`
  works outside Swarm.

## License

MIT

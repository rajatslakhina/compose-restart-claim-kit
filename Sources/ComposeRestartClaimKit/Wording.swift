/// The sentences the kit writes for a flagged claim.
enum Wording {
    static func correction(_ kind: RestartClaim.Kind) -> String {
        switch kind {
        case let .rule(rule, _):
            rule.correction
        case let .behaviour(service, event, _, actual, policy):
            "`\(service)` gets the restart policy `\(policy.written)` here, so "
                + (actual ? "the engine starts it again \(event.phrase)." : "it stays stopped \(event.phrase).")
                + (event == .daemonRestart || event == .stoppedThenDaemonRestart ? " (Docker docs.)" : "")
        case let .problem(finding):
            problem(finding)
        }
    }

    static func problem(_ finding: RestartProblemFinding) -> String {
        let place = finding.line == 0 ? "`\(finding.detail)` in the answer"
            : "`\(finding.detail)` for `\(finding.subject)` (line \(finding.line))"
        return switch finding.problem {
        case .invalidPolicy:
            "\(place): `docker compose config` passes it, but `docker compose up` fails (\"unknown policy\"); use "
                + "`no`, `always`, `on-failure` or `unless-stopped` (lowercase), or for `deploy.restart_policy` "
                + "`condition:` `none`, `on-failure` or `any`."
        case .retryCountNotOnFailure:
            "\(place): only `on-failure` takes a retry limit; `docker compose up` fails (\"maximum retry count can "
                + "only be used with 'on-failure'\")."
        case .negativeRetryCount:
            "\(place): `docker compose up` fails (\"maximum retry count cannot be negative\"); use `on-failure` "
                + "with no number for no limit."
        case .nonNumericRetryCount:
            "\(place): compose accepts it and the engine retries without a limit (the count reads as 0); write a "
                + "whole number, as in `on-failure:5`."
        case .restartNotString:
            "\(place): compose refuses the file (\"restart must be a string\"); write a policy such as `\"no\"` or "
                + "`always`."
        case .deployUnknownKey:
            "\(place) under `deploy.restart_policy`: compose refuses the file (\"Additional property ... is not "
                + "allowed\"); it takes `condition`, `delay`, `max_attempts` and `window`."
        case .deployMaxNotInteger:
            "`max_attempts: \(finding.detail)` for `\(finding.subject)` (line \(finding.line)): compose refuses the "
                + "file; it takes a whole number."
        case .restartOverridden:
            "`\(finding.subject)` sets both `restart:` and `deploy.restart_policy` (line \(finding.line)): compose "
                + "uses `deploy.restart_policy` and gives no warning, so the container gets "
                + "`\(effective(finding.detail))`; drop one of them."
        }
    }
}

extension Wording {
    /// "always -> no": the policy after the arrow.
    static func effective(_ detail: String) -> String {
        guard let arrow = detail.range(of: "-> ") else { return detail }
        return String(detail[arrow.upperBound...])
    }
}

extension RestartRule {
    /// What is so, for the rule stated wrongly.
    var correction: String {
        switch canonical(affirmed: true).0 {
        case .onFailureRestartsCleanExit:
            "`on-failure` restarts a container only when it exits with a non-zero code; one that exits 0 "
                + "stays stopped (`always` and `unless-stopped` restart it)."
        case .alwaysIgnoresCleanExit:
            "`always` and `unless-stopped` restart a container whatever its exit code, 0 included; only `on-failure` "
                + "looks at the code."
        case .manualStopRestarts:
            "A container you stop (`docker stop`, `docker compose stop`, `docker kill`) is not restarted by its "
                + "policy; `always` brings it back only when the Docker daemon restarts or someone starts it again, "
                + "and `docker compose down` removes it."
        case .unlessStoppedReturnsAfterReboot:
            "`unless-stopped` leaves a container you stopped stopped, even after the Docker daemon or the host "
                + "restarts; that is how it differs from `always` (Docker docs)."
        case .retryCountAnyPolicy:
            "Only `on-failure` takes a retry limit (`on-failure:5`); `always:5` or `unless-stopped:5` makes "
                + "`docker compose up` fail (\"maximum retry count can only be used with 'on-failure'\")."
        case .restartLoopNoDelay:
            "The engine waits before each restart, doubling the delay from 100 ms up to one minute, and resets it once "
                + "the container has run for 10 seconds; a crash loop is not a tight loop."
        case .configCatchesBadPolicy:
            "`docker compose config` passes an invalid restart policy (`always:3`, `sometimes`, `Always`); only "
                + "`docker compose up` reports it, when the engine creates the container (\"invalid restart policy\")."
        case .deployIgnored:
            "Docker Compose v2 applies `deploy.restart_policy` without Swarm: `condition` (`none`, `on-failure`, "
                + "`any`) and `max_attempts` become the container's restart policy (`delay` and `window` do not); only "
                + "the old docker-compose 1.x ignored it unless run with `--compatibility`."
        case .restartBeatsDeploy:
            "When a service sets both, compose uses `deploy.restart_policy` and ignores `restart:`, without a warning."
        case .unquotedNoRefused:
            "Docker Compose v2 reads unquoted `restart: no` as the string `no`, so it works; quoting it matters for "
                + "docker-compose 1.x and other YAML 1.1 tools."
        case .alwaysSameAsUnlessStopped:
            "`always` and `unless-stopped` differ after a daemon restart: `always` brings back a container that was "
                + "stopped by hand, `unless-stopped` leaves it stopped (Docker docs)."
        default:
            "The default restart policy is `no`: without `restart:` a container that exits or crashes stays stopped."
        }
    }
}

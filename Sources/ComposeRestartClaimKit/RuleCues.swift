/// The words that state each rule. A clause states a rule when the cue's topic is there, one of its phrases is there
/// in prose, and the clause holds no other negation than one just before the phrase (or, for a phrase that carries
/// its own, inside it), which turns the statement round.
struct RuleCue: Sendable {
    let rule: RestartRule
    let topic: @Sendable (Scan) -> Bool
    let phrases: [String]
    /// Words in the clause that make it state nothing for this cue.
    let excludes: [String]
    /// The phrases carry their own negation ("has no effect"): only a negation before them turns them.
    var ownNegation = false
}

enum RuleCues {
    static let all: [RuleCue] = exitCues + stopCues + rebootCues + retryCues + backoffCues + configCues + deployCues
        + quotingCues + sameCues + defaultCues

    /// Whether any of the words occurs in the clause, code included.
    static func has(_ scan: Scan, _ words: [String]) -> Bool {
        scan.anyPosition(of: words) != nil
    }

    static let comparisons = ["instead of", "rather than", "unlike", "as opposed to", "whereas", "compared to",
                              "compared with", "except", "while"]

    // MARK: Which policy a clause names

    /// A code span that is the policy, or sets it (`restart: always`, `--restart=always`), or "the `always` policy".
    static func names(_ scan: Scan, _ policy: RestartPolicyName) -> Bool {
        let value = policy.rawValue
        let spans = scan.codes.contains { span in
            let code = span.code.folded.trimmed.replacingOccurrences(of: "\"", with: "")
                .replacingOccurrences(of: "'", with: "")
            // `--restart=always` is Docker's; systemd's `Restart=always` is not.
            return code == value || code.hasPrefix(value + ":") || code.hasSuffix("restart: " + value)
                || code.hasSuffix("--restart=" + value) || code.hasSuffix("--restart " + value)
                || code.contains("restart: " + value + ":") || code.contains("--restart=" + value + ":")
        }
        if spans { return true }
        switch policy {
        case .onFailure, .unlessStopped: return Words.contains(scan.plain, value)
        case .always: return Words.containsAny(scan.plain, ["always policy", "always restart policy",
                                                            "policy always", "restart: always", "--restart=always"])
        case .no: return false
        }
    }

    static func namesAlwaysLike(_ scan: Scan) -> Bool {
        (names(scan, .always) || names(scan, .unlessStopped)) && !names(scan, .onFailure)
    }

    static func namesOnFailureOnly(_ scan: Scan) -> Bool {
        names(scan, .onFailure) && !names(scan, .always) && !names(scan, .unlessStopped)
    }

    static let policyWords = ["restartpolicy", "restartpolicies", "restart_policy", "--restart", "restart:",
                              "on-failure", "unless-stopped", "restart: always", "--restart=always"]

    static func namesAnyPolicy(_ scan: Scan) -> Bool {
        has(scan, policyWords) || RestartPolicyName.allCases.contains { names(scan, $0) }
    }

    // MARK: Events

    static let cleanExitWords = [
        "exit 0", "exits 0", "exit code 0", "exit code of 0", "exit status 0", "exits with 0", "exits with code 0",
        "exits with status 0", "exits with a 0", "exit code zero", "exits with zero", "code 0",
        "status 0", "exits cleanly", "exit cleanly", "clean exit", "cleanly exits", "exits successfully",
        "exit successfully", "successful exit", "exits normally", "exit normally", "normal exit", "finishes",
        "finished", "completes", "completed", "succeeds", "runs to completion", "is done"
    ]
    static let failureWords = [
        "non-zero", "nonzero", "non zero", "exit code 1", "exits 1", "exit 1", "exits with 1", "exits with an error",
        "exit with an error", "crashes", "crash", "crashed", "fails", "failed", "dies", "died", "panics",
        "errors out", "exits abnormally", "oom-killed", "out of memory", "segfaults", "error code", "an error"
    ]
    static let manualStopWords = [
        "docker stop", "docker compose stop", "docker-compose stop", "compose stop", "docker kill",
        "docker compose kill", "compose kill", "stop it manually", "stopped manually", "manually stopped",
        "manually stop", "manually stops", "stop it yourself", "stopped it yourself", "you stop", "you stopped",
        "you kill", "you killed", "stopped by hand", "stop it by hand", "killed manually", "manually killed",
        "docker compose down", "compose down", "docker-compose down", "docker rm -f", "explicitly stopped",
        "explicitly stop", "stopped explicitly", "manual stop", "stop the container", "stopping the container",
        "you stop the container", "deliberately stopped", "by hand", "you had stopped", "you'd stopped",
        "had been stopped", "were stopped manually", "was stopped manually"
    ]
    /// A time before the daemon restarts: what happens then is not about the restart.
    static let beforeDaemonWords = [
        "before the reboot", "before a reboot", "before the restart", "while the daemon is still running",
        "while the daemon is running", "while docker is running", "while the daemon keeps running",
        "until the daemon restarts", "until a reboot", "until the next reboot", "until docker restarts",
        "while docker keeps running", "as long as the daemon"
    ]

    /// "Brings it back right away": no daemon restart comes in between.
    static let immediateWords = ["right away", "immediately", "at once", "straight away", "within seconds",
                                 "within a few seconds", "after a few seconds", "shortly after", "right after",
                                 "a moment later", "seconds later", "a moment after", "moments after", "soon after",
                                 "just after", "as soon as"]

    static let downWords = ["docker compose down", "compose down", "docker-compose down", "docker rm -f"]

    /// "`always` brings back a container you stopped" holds once the daemon restarts, so it is wrong only when the
    /// clause says the container comes back at once, or was removed, or names `unless-stopped` alone.
    static func undoesStopNow(_ scan: Scan) -> Bool {
        has(scan, immediateWords + downWords) || names(scan, .unlessStopped) && !names(scan, .always)
    }

    static func daemonRestart(_ scan: Scan) -> Bool {
        (has(scan, daemonWords) || scan.context.daemonRestart) && !has(scan, beforeDaemonWords)
    }
    static let daemonWords = [
        "reboot", "reboots", "rebooted", "rebooting", "daemon restart", "daemon restarts", "the daemon restarts",
        "when docker restarts", "after docker restarts", "if docker restarts", "once docker restarts",
        "docker itself restarts", "docker daemon restarts", "restart docker", "restart the daemon", "restarting docker",
        "restarting the daemon", "restart the docker daemon", "the host restarts", "host restart", "host restarts",
        "the machine restarts", "the server restarts", "server reboot", "systemctl restart docker",
        "docker desktop restarts", "power cycle", "power loss", "dockerd restarts", "dockerd is restarted",
        "the daemon is restarted", "docker is restarted", "the vm restarts", "machine boots", "host boots",
        "system boots", "on boot", "at boot", "after boot", "the daemon comes back", "docker comes back up",
        "daemon starts again", "docker starts again", "daemon startup", "daemon restarted", "host restarted",
        "docker restarted", "machine restarted", "server restarted"
    ]
    /// Someone starts the container again: a manual stop is then over.
    static let manualRestartWords = [
        "docker start", "docker restart", "compose start", "compose restart", "compose up", "up -d", "you start",
        "you restart", "start it again yourself", "manually restart", "manually start", "restart it yourself",
        "start it yourself", "restart it by hand", "start it by hand"
    ]

    static let restartPhrases = [
        "restarts it", "restarts the container", "restarts them", "restarts", "restart it", "restart them", "restart",
        "is restarted", "are restarted", "gets restarted", "get restarted", "be restarted", "comes back",
        "come back", "comes back up", "brings it back", "brings them back", "bring it back", "brings back",
        "bring back", "brings the container back", "brings the containers back", "brings the service back",
        "starts it again", "starts the container again", "start the container again", "starts them again",
        "starts again", "start again", "is started again", "starts back up", "spins it back up", "keeps coming back",
        "keeps restarting", "relaunches", "revives", "brought back", "started again", "restarted"
    ]
    static let stayPhrases = [
        "stays stopped", "stay stopped", "stays down", "stay down", "stays exited", "stay exited", "stays dead",
        "remains stopped", "remain stopped", "remains exited", "remains down", "is left stopped", "left stopped",
        "leaves it stopped", "leaves it exited", "leaves it down", "leaves them stopped", "stays off", "stay off"
    ]
    static let anyExitPhrases = [
        "regardless of the exit code", "regardless of exit code", "regardless of its exit code",
        "whatever the exit code", "whatever its exit code", "no matter the exit code", "no matter what exit code",
        "no matter how it exits", "no matter why it exits", "on any exit", "every time it exits",
        "whenever it exits", "any time it exits", "each time it exits", "even on a clean exit",
        "even when it exits cleanly", "even if it exits cleanly", "even when it succeeds", "even on success",
        "even after a clean exit", "even if it exits with 0", "even when it exits with 0", "even with exit code 0",
        "for any exit code", "on every exit", "irrespective of the exit code"
    ]
    static let onlyErrorPhrases = [
        "only on failure", "only when it fails", "only if it fails", "only on a non-zero", "only for non-zero",
        "only on non-zero", "only when it exits with a non-zero", "only when the exit code is non-zero",
        "only if the exit code is non-zero", "only on errors", "only on an error", "only after a failure",
        "only when it crashes", "only if it crashes", "only on crashes", "only on a crash", "only after a crash",
        "only when it errors", "only if it errors", "only when something goes wrong", "only for crashes",
        "only for failures", "only on failures", "only for errors", "only with a non-zero", "only non-zero"
    ]
    static let healthWords = ["unhealthy", "healthcheck", "health check", "healthy", "liveness", "autoheal"]
    static let restartTrueWords = ["restart: true", "restart:true", "restart true"]

    /// Words that put the clause beside another kit's topic or another tool.
    static let foreign = healthWords + restartTrueWords + ["depends_on", "depends on", "docker compose restart",
                                                           "compose restart", "docker-compose restart",
                                                           "docker restart", "docker container restart"]

    // MARK: Exit codes

    static func onFailureExit(_ scan: Scan) -> Bool {
        namesOnFailureOnly(scan) && has(scan, cleanExitWords)
    }

    static func alwaysExit(_ scan: Scan) -> Bool {
        namesAlwaysLike(scan) && has(scan, cleanExitWords)
    }

    /// "Even though `restart: always` is in the file": a concession, not a claim about the policy.
    static let concessions = ["even though", "although", "despite", "in spite of", "though"]

    static let exitExcludes = foreign + comparisons + manualStopWords + daemonWords + concessions

    static let exitCues: [RuleCue] = [
        RuleCue(rule: .onFailureRestartsCleanExit, topic: onFailureExit, phrases: restartPhrases,
                excludes: exitExcludes),
        RuleCue(rule: .onFailureIgnoresCleanExit, topic: onFailureExit, phrases: stayPhrases, excludes: exitExcludes),
        RuleCue(rule: .onFailureRestartsCleanExit, topic: onFailureAnyExit, phrases: anyExitPhrases,
                excludes: exitExcludes, ownNegation: true),
        RuleCue(rule: .onFailureIgnoresCleanExit, topic: namesOnFailureOnly, phrases: onlyErrorPhrases,
                excludes: exitExcludes),
        RuleCue(rule: .alwaysRestartsCleanExit, topic: alwaysExit, phrases: restartPhrases, excludes: exitExcludes),
        RuleCue(rule: .alwaysIgnoresCleanExit, topic: alwaysExit, phrases: stayPhrases, excludes: exitExcludes),
        RuleCue(rule: .alwaysRestartsCleanExit, topic: namesAlwaysLike, phrases: anyExitPhrases,
                excludes: exitExcludes, ownNegation: true),
        RuleCue(rule: .alwaysIgnoresCleanExit, topic: namesAlwaysLike, phrases: onlyErrorPhrases,
                excludes: exitExcludes),
        RuleCue(rule: .onFailureIgnoresCleanExit, topic: onFailureOnlyFailure, phrases: onlyRestartPhrases,
                excludes: exitExcludes),
        RuleCue(rule: .alwaysIgnoresCleanExit, topic: alwaysOnlyFailure, phrases: onlyRestartPhrases,
                excludes: exitExcludes)
    ]

    /// "Restarts it only when it crashes": "only" with the verb, and a failure in the clause.
    static let onlyRestartPhrases = ["only restarts", "restarts only", "only restart", "only brings it back",
                                     "only comes back", "only gets restarted", "is only restarted", "only kicks in"]

    /// "Each time it exits with a non-zero code" is not "on any exit".
    static func onFailureAnyExit(_ scan: Scan) -> Bool {
        namesOnFailureOnly(scan) && !has(scan, ["non-zero", "nonzero", "non zero", "an error", "error code", "fails",
                                                "crash", "crashes"])
    }

    static func onFailureOnlyFailure(_ scan: Scan) -> Bool {
        namesOnFailureOnly(scan) && has(scan, failureWords) && !has(scan, cleanExitWords)
    }

    static func alwaysOnlyFailure(_ scan: Scan) -> Bool {
        namesAlwaysLike(scan) && has(scan, failureWords) && !has(scan, cleanExitWords)
    }

    // MARK: Manual stops

    static func manualStop(_ scan: Scan) -> Bool {
        namesAnyPolicy(scan) && has(scan, manualStopWords) && !daemonRestart(scan)
    }

    static let stopExcludes = foreign + manualRestartWords + ["remove", "removes", "removed", "deletes", "deleted"]

    static let stopCues: [RuleCue] = [
        RuleCue(rule: .manualStopRestarts, topic: manualStop, phrases: restartPhrases, excludes: stopExcludes),
        RuleCue(rule: .manualStopStays, topic: manualStop, phrases: stayPhrases, excludes: stopExcludes)
    ]

    // MARK: Daemon restarts

    static func unlessStoppedReboot(_ scan: Scan) -> Bool {
        names(scan, .unlessStopped) && !names(scan, .always) && daemonRestart(scan)
            && (has(scan, manualStopWords) || scan.context.manualStop)
    }

    /// "Comes back only if it was running": the running case, which does come back.
    static let rebootExcludes = foreign + comparisons + manualRestartWords + ["was running", "were running",
                                                                              "if running", "only if", "only when"]

    static let rebootCues: [RuleCue] = [
        RuleCue(rule: .unlessStoppedReturnsAfterReboot, topic: unlessStoppedReboot, phrases: restartPhrases,
                excludes: rebootExcludes),
        RuleCue(rule: .unlessStoppedStaysAfterReboot, topic: unlessStoppedReboot, phrases: stayPhrases,
                excludes: rebootExcludes)
    ]
}

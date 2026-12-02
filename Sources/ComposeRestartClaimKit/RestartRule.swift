/// A general statement about restart policies, never one where the Docker docs and Docker Compose 2.32.4 / Engine 27.4
/// disagree. Two rules rest on the docs alone (what a daemon restart does), because the oracle could not restart a
/// daemon it shares; one (that `docker kill` counts as a manual stop) rests on the engine alone, the docs saying only
/// "manually stopped".
/// Where they differ (whether `docker compose run` follows the service's policy, the `condition` default and the
/// `delay`/`window` keys of `deploy.restart_policy`, the "runs for 10 seconds" rule) the kit reads nothing.
public enum RestartRule: String, Sendable, Hashable, CaseIterable {
    /// `on-failure` restarts a container that exits with code 0. Wrong: it acts only on a non-zero exit code.
    case onFailureRestartsCleanExit
    /// `on-failure` leaves a container that exits 0 stopped. Holds.
    case onFailureIgnoresCleanExit
    /// `always` (or `unless-stopped`) leaves a container that exits 0 stopped, or restarts only on a crash. Wrong:
    /// both restart it whatever the exit code.
    case alwaysIgnoresCleanExit
    /// `always` and `unless-stopped` restart a container whatever its exit code. Holds.
    case alwaysRestartsCleanExit
    /// A restart policy brings back a container stopped with `docker stop`, `docker compose stop` or `docker kill`.
    /// Wrong: a manual stop is left alone until the daemon restarts or someone starts it again.
    case manualStopRestarts
    /// A manually stopped container stays stopped. Holds.
    case manualStopStays
    /// `unless-stopped` brings back a container you stopped once the Docker daemon (or the host) restarts. Wrong (the
    /// docs): that is the one thing it does not do; `always` does.
    case unlessStoppedReturnsAfterReboot
    /// A stopped `unless-stopped` container stays stopped after a daemon restart. Holds.
    case unlessStoppedStaysAfterReboot
    /// `always` or `unless-stopped` take a retry limit (`always:5`). Wrong: the engine refuses it ("maximum retry count
    /// can only be used with 'on-failure'").
    case retryCountAnyPolicy
    /// Only `on-failure` takes a retry limit. Holds.
    case retryCountOnFailureOnly
    /// A crashing container is restarted in a tight loop, with no delay. Wrong: the delay doubles from 100 ms up to a
    /// minute.
    case restartLoopNoDelay
    /// Restarts back off. Holds.
    case restartBackoff
    /// `docker compose config` catches an invalid restart policy (`always:3`, `sometimes`, `Always`). Wrong: it passes
    /// them; only `docker compose up` (the engine, at create) refuses them.
    case configCatchesBadPolicy
    /// Only `up`/`create` reports an invalid policy. Holds.
    case upCatchesBadPolicy
    /// `deploy.restart_policy` is ignored outside Swarm. A caveat, not wrong: docker-compose 1.x ignored it (unless
    /// `--compatibility`), but Docker Compose v2 applies its `condition` and `max_attempts` to the container.
    case deployIgnored
    /// Compose v2 applies `deploy.restart_policy`. Holds.
    case deployApplied
    /// When both are set, the service's `restart:` wins over `deploy.restart_policy`. Wrong: `deploy.restart_policy`
    /// wins, silently.
    case restartBeatsDeploy
    /// `deploy.restart_policy` wins. Holds.
    case deployBeatsRestart
    /// Unquoted `restart: no` is read as `false` and refused. A caveat: docker-compose 1.x and YAML 1.1 tools did so,
    /// but Docker Compose v2 reads it as the string `no`.
    case unquotedNoRefused
    /// Compose v2 accepts unquoted `no`. Holds.
    case unquotedNoAccepted
    /// `always` and `unless-stopped` behave the same. Wrong: after a daemon restart, `always` brings back a container
    /// that was stopped and `unless-stopped` does not.
    case alwaysSameAsUnlessStopped
    /// They differ. Holds.
    case alwaysDiffersFromUnlessStopped
    /// Containers restart by default, or the default policy is something other than `no`. Wrong: the default is `no`.
    case defaultRestarts
    /// The default is `no`. Holds.
    case defaultNo

    public var holds: Bool {
        !Self.index(of: self).isMultiple(of: 2)
    }

    /// Stated, it needs a second look rather than a correction: it is right for some setups.
    public var isCaveat: Bool {
        self == .deployIgnored || self == .unquotedNoRefused
    }

    /// The rule that says the opposite.
    var opposite: RestartRule {
        let index = Self.index(of: self)
        return Self.allCases[index.isMultiple(of: 2) ? index + 1 : index - 1]
    }

    static func index(of rule: RestartRule) -> Int {
        allCases.indices.reduce(0) { allCases[$1] == rule ? $1 : $0 }
    }

    /// The rule and whether it is stated true, written with the not-holding rule of its pair.
    func canonical(affirmed: Bool) -> (RestartRule, Bool) {
        holds ? (opposite, !affirmed) : (self, affirmed)
    }
}

/// A restart policy as the Docker engine knows it.
public enum RestartPolicyName: String, Sendable, Hashable, CaseIterable {
    case no
    case always
    case onFailure = "on-failure"
    case unlessStopped = "unless-stopped"
}

/// The policy a container gets: its name and, for `on-failure`, the retry limit (0 is no limit).
public struct RestartPolicy: Sendable, Hashable {
    public let name: RestartPolicyName
    public let maxRetries: Int

    public init(name: RestartPolicyName, maxRetries: Int = 0) {
        self.name = name
        self.maxRetries = maxRetries
    }

    /// How the policy is written in a compose file.
    var written: String {
        maxRetries > 0 ? "\(name.rawValue):\(maxRetries)" : name.rawValue
    }
}

/// What happens to a container, for a claim about whether it comes back.
public enum RestartEvent: String, Sendable, Hashable, CaseIterable {
    /// Its process exits with a non-zero code or crashes.
    case failure
    /// Its process exits with code 0.
    case cleanExit
    /// `docker stop`, `docker compose stop`, `docker kill`.
    case manualStop
    /// The Docker daemon or the host restarts while the container runs.
    case daemonRestart
    /// It was stopped by hand, then the daemon or the host restarted.
    case stoppedThenDaemonRestart

    /// Whether the engine starts the container again; `nil` where the kit does not judge (`on-failure` after a daemon
    /// restart: the docs say no, and the oracle could not restart a shared daemon to check).
    func restarts(under policy: RestartPolicyName) -> Bool? {
        switch self {
        case .failure: policy != .no
        case .cleanExit: policy == .always || policy == .unlessStopped
        case .manualStop: false
        case .daemonRestart: policy == .onFailure ? nil : policy != .no
        case .stoppedThenDaemonRestart: policy == .onFailure ? nil : policy == .always
        }
    }

    /// The event in words.
    var phrase: String {
        switch self {
        case .failure: "when it exits with an error"
        case .cleanExit: "when it exits with code 0"
        case .manualStop: "after a manual stop"
        case .daemonRestart: "after the Docker daemon restarts"
        case .stoppedThenDaemonRestart: "after it was stopped and the Docker daemon restarted"
        }
    }
}

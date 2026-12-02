/// Something in a compose file's restart settings that Docker Compose 2.32.4 refuses, or accepts while doing something
/// else than it says.
public enum RestartProblem: String, Sendable, Hashable, CaseIterable {
    /// A policy the engine does not know (`sometimes`, `Always`, `yes`, a `condition:` such as `on_failure`):
    /// `docker compose config` passes it, `docker compose up` fails ("unknown policy").
    case invalidPolicy
    /// A retry limit on another policy than `on-failure` (`always:3`, `unless-stopped:2`, `max_attempts` with
    /// `condition: any`): `up` fails ("maximum retry count can only be used with 'on-failure'").
    case retryCountNotOnFailure
    /// `on-failure:-1`: `up` fails ("maximum retry count cannot be negative").
    case negativeRetryCount
    /// `on-failure:abc`: accepted, and the container is retried without a limit.
    case nonNumericRetryCount
    /// `restart:` written as a boolean, a number or a list: `docker compose config` refuses the file ("must be a
    /// string"). Unquoted `no` is a string to Compose v2.
    case restartNotString
    /// A key under `deploy.restart_policy` other than `condition`, `delay`, `max_attempts`, `window`:
    /// "Additional property ... is not allowed".
    case deployUnknownKey
    /// `max_attempts` that is not a whole number: compose refuses the file.
    case deployMaxNotInteger
    /// `restart:` and `deploy.restart_policy` both set and saying different things: compose uses
    /// `deploy.restart_policy`, silently. A caution, not an error.
    case restartOverridden
}

/// One problem and where it is.
public struct RestartProblemFinding: Sendable, Hashable {
    public let problem: RestartProblem
    /// The service whose settings hold the problem; empty for a value written in the answer's prose.
    public let subject: String
    /// The line of the file the problem is on; 0 for a value written in prose.
    public let line: Int
    /// What the problem is about: the value, the key.
    public let detail: String

    public init(problem: RestartProblem, subject: String, line: Int, detail: String) {
        self.problem = problem
        self.subject = subject
        self.line = line
        self.detail = detail
    }

    /// The file still runs, but not as written.
    var isCaution: Bool {
        problem == .restartOverridden
    }
}

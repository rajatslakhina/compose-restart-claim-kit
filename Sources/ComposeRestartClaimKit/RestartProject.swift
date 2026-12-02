/// A service and the policy its containers get.
public struct RestartService: Sendable, Hashable {
    public let name: String
    public let line: Int
    /// The policy the engine applies: `deploy.restart_policy` when it has a valid `condition`, else `restart:`, else
    /// `no`; `nil` when the file's value is invalid or the kit cannot tell (`deploy.restart_policy` without
    /// `condition`, where the docs say `any` and Compose 2.32.4 gives `no`).
    public let policy: RestartPolicy?
}

/// The restart settings of a compose file, and the problems compose has with them.
public struct RestartProject: Sendable, Hashable {
    public let services: [RestartService]
    public let problems: [RestartProblemFinding]

    /// Reads a compose file; `nil` when it is not one this reader follows.
    public static func read(_ source: String) -> RestartProject? {
        ProjectReader.read(source)
    }

    public func service(named name: String) -> RestartService? {
        services.first { $0.name == name }
    }

    /// Any service sets a policy other than the default.
    public var hasPolicies: Bool {
        services.contains { $0.policy.map { $0.name != .no } ?? true }
    }

    static func looksLikeCompose(_ text: String) -> Bool {
        text.components(separatedBy: "\n").contains { $0.hasPrefix("services:") }
    }
}

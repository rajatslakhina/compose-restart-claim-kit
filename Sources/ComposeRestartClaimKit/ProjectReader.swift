/// Reads the restart settings of a compose file as Docker Compose 2.32.4 and Engine 27.4 treat them.
enum ProjectReader {
    static let deployKeys: Set<String> = ["condition", "delay", "max_attempts", "window"]
    static let booleans: Set<String> = ["true", "True", "TRUE", "false", "False", "FALSE"]
    static let conditions: [String: RestartPolicyName] = ["none": .no, "on-failure": .onFailure, "any": .always,
                                                          "always": .always, "unless-stopped": .unlessStopped]

    static func read(_ source: String) -> RestartProject? {
        guard RestartProject.looksLikeCompose(source), let root = try? ComposeYAML.parse(source),
              let entries = root["services"]?.entries else { return nil }
        let lines = source.components(separatedBy: "\n")
        var services: [RestartService] = []
        var problems: [RestartProblemFinding] = []
        for entry in entries {
            let (policy, found) = service(entry, lines: lines)
            services.append(RestartService(name: entry.key, line: entry.line, policy: policy))
            problems += found
        }
        return RestartProject(services: services, problems: problems)
    }

    /// A policy written as compose and `docker run --restart` take it: a name and, for `on-failure`, a limit.
    enum Parsed: Equatable {
        case policy(RestartPolicy)
        case problem(RestartProblem)
    }

    static func parse(_ text: String) -> Parsed {
        let parts = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let name = parts[0].isEmpty && parts.count == 1 ? .no : RestartPolicyName(rawValue: parts[0]) else {
            return .problem(.invalidPolicy)
        }
        guard parts.count == 2 else { return .policy(RestartPolicy(name: name)) }
        guard name == .onFailure else { return .problem(.retryCountNotOnFailure) }
        guard let count = Int(parts[1]) else { return .problem(.nonNumericRetryCount) }
        return count < 0 ? .problem(.negativeRetryCount) : .policy(RestartPolicy(name: name, maxRetries: count))
    }

    static func service(_ entry: ComposeEntry, lines: [String]) -> (RestartPolicy?, [RestartProblemFinding]) {
        var problems: [RestartProblemFinding] = []
        func report(_ problem: RestartProblem, _ line: Int, _ detail: String) {
            problems.append(RestartProblemFinding(problem: problem, subject: entry.key, line: line, detail: detail))
        }
        var restart: RestartPolicy?? = .none
        if let field = entry.value.entry("restart") {
            restart = .some(fieldPolicy(field, lines: lines, report: report))
        }
        var deploy: RestartPolicy?? = .none
        if let section = entry.value["deploy"]?.entry("restart_policy") {
            deploy = .some(deployPolicy(section, report: report))
        }
        if case let .some(.some(fromDeploy)) = deploy, case let .some(.some(fromRestart)) = restart,
           fromDeploy != fromRestart, let field = entry.value.entry("restart") {
            report(.restartOverridden, field.line, "\(fromRestart.written) -> \(fromDeploy.written)")
        }
        switch (deploy, restart) {
        case let (.some(.some(policy)), _): return (policy, problems)
        case (.some(.none), _): return (nil, problems)
        case let (.none, .some(policy)): return (policy, problems)
        case (.none, .none): return (RestartPolicy(name: .no), problems)
        }
    }

    static func fieldPolicy(_ field: ComposeEntry, lines: [String],
                            report: (RestartProblem, Int, String) -> Void) -> RestartPolicy? {
        switch field.value {
        case .null:
            return RestartPolicy(name: .no)
        case .list, .map:
            report(.restartNotString, field.line, "a list or mapping")
            return nil
        case let .scalar(text):
            let raw = field.line - 1 < lines.count ? lines[field.line - 1] : ""
            let afterKey = raw.drop { $0 != ":" }.dropFirst().trimmed
            let quoted = afterKey.hasPrefix("\"") || afterKey.hasPrefix("'")
            if !quoted, booleans.contains(text) || Double(text) != nil {
                report(.restartNotString, field.line, text)
                return nil
            }
            switch parse(text) {
            case let .policy(policy):
                return policy
            case .problem(.nonNumericRetryCount):
                report(.nonNumericRetryCount, field.line, text)
                return RestartPolicy(name: .onFailure)
            case let .problem(problem):
                report(problem, field.line, text)
                return nil
            }
        }
    }

    static func deployPolicy(_ section: ComposeEntry, report: (RestartProblem, Int, String) -> Void) -> RestartPolicy? {
        for field in section.value.entries ?? [] where !deployKeys.contains(field.key) && !field.key.hasPrefix("x-") {
            report(.deployUnknownKey, field.line, field.key)
        }
        var limit = 0
        if let field = section.value.entry("max_attempts") {
            guard let count = field.value.text.flatMap({ Int($0) }) else {
                report(.deployMaxNotInteger, field.line, field.value.text ?? "a list")
                return nil
            }
            limit = count
        }
        guard let field = section.value.entry("condition") else {
            if limit != 0 { report(.retryCountNotOnFailure, section.line, "max_attempts: \(limit)") }
            return nil
        }
        let condition = field.value.text ?? "a list"
        guard let name = conditions[condition] else {
            report(.invalidPolicy, field.line, "condition: \(condition)")
            return nil
        }
        if limit != 0, name != .onFailure, name != .no {
            report(.retryCountNotOnFailure, field.line, "condition: \(condition) with max_attempts")
            return nil
        }
        return RestartPolicy(name: name, maxRetries: name == .onFailure ? max(limit, 0) : 0)
    }
}

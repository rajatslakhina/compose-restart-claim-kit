import Foundation

/// Reads what an answer says about restart policies: general statements, what a service of the conversation's file
/// does after an exit, a stop or a daemon restart, policies written in prose, and the problems of the answer's own
/// compose file.
public struct RestartClaimReader: Sendable {
    public init() {}

    /// Sentences about other tools that also restart things (Kubernetes, systemd, process managers).
    static let elsewhere = ["kubernetes", "k8s", "helm", "systemd", "unit file", "kubelet", "pod", "pods",
                            "restartpolicy:", "liveness", "nomad", "ecs", "task definition", "cloud run", "podman",
                            "pm2", "supervisord", "supervisor", "launchd", "launchctl", "upstart", "runit", "erlang",
                            "elixir", "akka", "celery", "airflow", "terraform", "ansible", "github actions",
                            "jenkins", "gitlab", "circleci", "windows service", "iis", "nginx", "fly.io", "heroku"]
    /// Swarm words: a sentence that names them is read only when it is about `deploy.restart_policy`.
    static let swarmWords = ["swarm", "docker service", "stack deploy", "docker stack", "restart-condition",
                             "restart-max-attempts", "restart-delay"]

    public func claims(in text: String, scene: RestartScene) -> [RestartClaim] {
        guard scene.aboutRestart else { return [] }
        var claims = scene.answerProblems.map { RestartClaim(kind: .problem($0), sentence: "line \($0.line)") }
        for block in AnswerBlocks.split(text) where block.kind == .prose {
            for sentence in Sentences.split(Self.readable(block.lines)) where !sentence.hasSuffix("?") {
                let plain = Sentences.plain(sentence)
                guard !Words.containsAny(plain, Self.elsewhere) else { continue }
                if Words.containsAny(plain, Self.swarmWords), !Words.containsAny(plain, ["restart_policy", "deploy"]) {
                    continue
                }
                claims += self.claims(sentence: sentence, scene: scene)
            }
        }
        return claims
    }

    func claims(sentence: String, scene: RestartScene) -> [RestartClaim] {
        let text = Self.normalized(Self.unquoted(sentence))
        let context = SentenceContext(sentence: text, answerShowsFile: scene.answerShowsFile)
        var kinds: [RestartClaim.Kind] = Self.proseProblems(sentence).map { .problem($0) }
        for raw in Self.clauses(text) {
            let scan = Scan(Clause(raw), context: context)
            var statements = rules(scan)
            for extra in [Self.precedence(scan), Self.defaultIsNo(scan)].compactMap(\.self)
                where !statements.contains(extra) {
                statements.append(extra)
            }
            let undoneStop = Statement(rule: .manualStopRestarts, affirmed: true)
            statements.removeAll { $0 == undoneStop && !RuleCues.undoesStopNow(scan) }
            kinds += statements.map { .rule($0.rule, affirmed: $0.affirmed) }
            if statements.isEmpty, let project = scene.project, !context.afterUnshownChange {
                kinds += BehaviourReader.claims(Scan(Clause(Self.withoutAsides(raw)), context: context),
                                                project: project)
            }
        }
        var unique: [RestartClaim.Kind] = []
        for kind in kinds where !unique.contains(kind) { unique.append(kind) }
        return unique.map { RestartClaim(kind: $0, sentence: sentence) }
    }

    static let quotes = CharacterSet(charactersIn: "\"'")

    /// "The default restart policy is `no`": the `no` is code, so its negation is not the clause's.
    static func defaultIsNo(_ scan: Scan) -> Statement? {
        guard !scan.clause.isInstruction, scan.negations == 0, RuleCues.defaultTopic(scan),
              scan.codes.contains(where: { $0.code.folded.trimmed.trimmingCharacters(in: quotes) == "no" }),
              Words.containsAny(scan.plain, RuleCues.defaultNoPhrases) else { return nil }
        return Statement(rule: .defaultRestarts, affirmed: false)
    }

    /// The sentence's clauses, a clause that is only code joined to the next: "`on-failure`: on any exit".
    static func clauses(_ text: String) -> [String] {
        var joined: [String] = []
        var pending: String?
        for clause in Sentences.clauses(text).flatMap(splitComparisons) {
            let lead = pending.map { $0 + ": " } ?? ""
            pending = nil
            if Sentences.prose(clause).allSatisfy({ $0 == "\u{2022}" || $0 == "*" || $0.isWhitespace }) {
                pending = lead + clause
            } else {
                joined.append(lead + clause)
            }
        }
        return joined + (pending.map { [$0] } ?? [])
    }

    /// ", just like `on-failure`": a comparison tacked on after a statement is a clause of its own.
    static let comparisonJoints = [", just like ", ", exactly like ", ", same as ", ", like "]

    static func splitComparisons(_ clause: String) -> [String] {
        var parts = [clause]
        for joint in comparisonJoints {
            parts = parts.flatMap { $0.components(separatedBy: joint) }
        }
        return parts.map(\.trimmed).filter { !$0.isEmpty }
    }

    /// Phrases where "restart" is a noun, joined so the verb cues do not read them: "the restart policy" is not
    /// "restarts".
    static let nounPhrases = [("restart policy", "restartpolicy"), ("restart policies", "restartpolicies"),
                              ("restart count", "restartcount"), ("restart loop", "restartloop"),
                              ("restart delay", "restartdelay"), ("restart attempts", "restartattempts"),
                              ("restart attempt", "restartattempt"), ("restart behavior", "restartbehavior"),
                              ("restart behaviour", "restartbehaviour"), ("restart setting", "restartsetting"),
                              ("restart rules", "restartrules")]

    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard !piece.isCode else { return "`" + piece.text + "`" }
            var prose = piece.text.replacingOccurrences(of: " or not", with: " or otherwise", options: .caseInsensitive)
            for (phrase, joined) in nounPhrases {
                prose = prose.replacingOccurrences(of: phrase, with: joined, options: .caseInsensitive)
            }
            return prose
        }.joined()
    }

    struct Statement: Hashable {
        let rule: RestartRule
        let affirmed: Bool
    }

    /// The rules a clause states. An instruction states nothing. A phrase that overlaps another cue's phrase which
    /// starts earlier gives way to it; two cues that still contradict each other state nothing.
    func rules(_ scan: Scan) -> [Statement] {
        guard !scan.clause.isInstruction else { return [] }
        var found: [(statement: Statement, range: Range<String.Index>)] = []
        for cue in RuleCues.all where !Words.containsAny(scan.plain, cue.excludes) && cue.topic(scan) {
            guard let (phrase, words) = scan.match(cue.phrases), !scan.hypothetical(before: phrase),
                  let negated = scan.turned(at: phrase, words: words, own: cue.ownNegation) else { continue }
            let (rule, affirmed) = cue.rule.canonical(affirmed: !negated)
            let range = phrase..<scan.plain.index(phrase, offsetBy: words.count)
            found.append((Statement(rule: rule, affirmed: affirmed), range))
        }
        let kept = found.filter { item in
            !found.contains { other in
                other.range.overlaps(item.range) && other.range.lowerBound < item.range.lowerBound
            }
        }.map(\.statement)
        var unique: [Statement] = []
        for statement in kept where !unique.contains(statement) { unique.append(statement) }
        return unique.filter { !unique.contains(Statement(rule: $0.rule, affirmed: !$0.affirmed)) }
    }

    static let winPhrases = ["takes precedence", "take precedence", "wins", "win", "overrides", "override",
                             "takes priority", "take priority", "has priority", "has precedence", "beats", "trumps",
                             "supersedes", "replaces", "is used", "is the one used", "applies", "is applied"]
    static let losePhrases = ["is ignored", "gets ignored", "is overridden", "gets overridden", "loses", "is overruled",
                              "is superseded", "is replaced", "is discarded", "is dropped", "is overwritten"]

    /// "`restart:` overrides `deploy.restart_policy`", "`restart: always` is overridden by `deploy.restart_policy`":
    /// which of the two the clause says the engine uses, by which it names first.
    static func precedence(_ scan: Scan) -> Statement? {
        guard !scan.clause.isInstruction, !RuleCues.has(scan, RuleCues.foreign) else { return nil }
        let service = RuleCues.serviceKeyPosition(scan)
        let deploy = RuleCues.deployPosition(scan)
        let both = RuleCues.has(scan, ["both", "the other", "either", "together"])
        guard service != nil || deploy != nil, service != nil && deploy != nil || both else { return nil }
        let win = scan.match(winPhrases)
        let lose = scan.match(losePhrases)
        // The subject is the key named last before the verb: "`deploy...` gives it `always` and its `restart:` is
        // ignored" is about `restart:`.
        guard let verb = Scan.earlier(win, lose),
              let subject = [service, deploy].compactMap(\.self).filter({ $0 < verb.position }).max(),
              !scan.hypothetical(before: verb.position),
              let negated = scan.turned(at: verb.position, words: verb.phrase) else { return nil }
        let subjectIsService = subject == service
        let wins = (verb.phrase == win?.phrase && verb.position == win?.position) == subjectIsService
        return Statement(rule: .restartBeatsDeploy, affirmed: wins != negated)
    }

    static let mistakeWords = ["refuses", "refused", "invalid", "error", "not allowed", "unknown", "wrong", "mistake",
                               "instead", "rejects", "fails", "typo", "won't work", "doesn't work", "broken"]

    /// "Set `restart: always:5`": a policy the answer writes in prose that the engine refuses or misreads.
    static func proseProblems(_ sentence: String) -> [RestartProblemFinding] {
        let text = unquoted(sentence)
        let plain = Sentences.plain(text)
        guard Sentences.negationCount(Sentences.prose(text)) == 0,
              !Words.containsAny(plain, mistakeWords) else {
            return []
        }
        return Sentences.codeSpans(text).compactMap { span in
            let code = span.trimmed
            var value: String?
            for prefix in ["restart:", "--restart=", "--restart "] where code.hasPrefix(prefix) {
                value = String(code.dropFirst(prefix.count)).trimmed
            }
            guard var policy = value, !policy.isEmpty, !["true", "false"].contains(policy) else { return nil }
            policy = policy.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            guard case let .problem(problem) = ProjectReader.parse(policy) else { return nil }
            return RestartProblemFinding(problem: problem, subject: "", line: 0, detail: policy)
        }
    }

    /// The lines that state something, list markers dropped. Headings, blockquotes (someone else's words) and
    /// table rows state nothing, and neither do the items of a list whose lead line compares or denies.
    static func readable(_ lines: [String]) -> [String] {
        var kept: [String] = []
        var quietList = false
        for line in lines {
            let trimmed = line.trimmed
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix(">") || trimmed.hasPrefix("|") {
                continue
            }
            let item = withoutMarker(line)
            if item != line {
                if !quietList { kept.append(item) }
                continue
            }
            let plain = Sentences.plain(trimmed)
            quietList = trimmed.hasSuffix(":") && (Sentences.negationCount(plain) > 0
                || Words.containsAny(plain, RuleCues.comparisons))
            kept.append(line)
        }
        return kept
    }

    /// `- item`, `* item`, `1. item`: the item's text.
    static func withoutMarker(_ line: String) -> String {
        let trimmed = line.trimmed
        for marker in ["- ", "* ", "+ "] where trimmed.hasPrefix(marker) { return String(trimmed.dropFirst(2)) }
        if let dot = trimmed.firstIndex(of: "."), dot != trimmed.startIndex,
           trimmed[..<dot].allSatisfy(\.isNumber), trimmed[dot...].hasPrefix(". ") {
            return String(trimmed[trimmed.index(dot, offsetBy: 2)...])
        }
        return line
    }

    /// The sentence without quoted prose, code inside the quotes included: a claim in quotes is someone else's, and
    /// a quoted error message states nothing. A sentence whose quotes do not pair up is kept whole.
    static func unquoted(_ sentence: String) -> String {
        var text = ""
        var inQuote = false
        for piece in Sentences.pieces(sentence) {
            if piece.isCode {
                if !inQuote { text += "`" + piece.text + "`" }
                continue
            }
            let characters = Array(piece.text)
            for (index, character) in characters.enumerated() {
                if isQuote(characters, at: index) {
                    inQuote.toggle()
                } else if !inQuote {
                    text.append(character)
                }
            }
        }
        return inQuote ? sentence : text
    }

    /// The sentence without parenthesised asides, code inside them included.
    static func withoutAsides(_ sentence: String) -> String {
        var text = ""
        var depth = 0
        var inCode = false
        for character in sentence {
            if character == "`" { inCode.toggle() }
            if !inCode, character == "(" {
                depth += 1
                continue
            }
            if !inCode, character == ")", depth > 0 {
                depth -= 1
                continue
            }
            if depth == 0 { text.append(character) }
        }
        return depth == 0 ? text : sentence
    }

    /// A double or curly quote, or a straight single quote that opens after a space or closes before one; an
    /// apostrophe inside a word (`service's`) is neither.
    static func isQuote(_ characters: [Character], at index: Int) -> Bool {
        let character = characters[index]
        if "\"\u{201C}\u{201D}\u{2018}\u{2019}".contains(character) {
            return character != "\u{2019}" || !Words.isWord(index + 1 < characters.count ? characters[index + 1] : nil)
        }
        guard character == "'" else { return false }
        let before = index > 0 ? characters[index - 1] : nil
        let after = index + 1 < characters.count ? characters[index + 1] : nil
        return Words.isWord(before) != Words.isWord(after)
    }
}

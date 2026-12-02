/// Judges claims: rules against what the engine and compose do, what a service is said to do against its policy in
/// the conversation's file, file problems by what compose does with them.
struct RestartEvaluator {
    func judge(_ claim: RestartClaim) -> RestartFinding {
        let holds: Bool
        switch claim.kind {
        case let .rule(rule, affirmed):
            holds = affirmed == rule.holds
            if !holds, rule.isCaveat {
                return RestartFinding(claim: claim, severity: .caution, correction: Wording.correction(claim.kind))
            }
        case let .behaviour(_, _, stated, actual, _):
            holds = stated == actual
        case let .problem(finding):
            return RestartFinding(claim: claim, severity: finding.isCaution ? .caution : .wrong,
                                  correction: Wording.problem(finding))
        }
        return RestartFinding(claim: claim, severity: holds ? .holds : .wrong,
                              correction: holds ? nil : Wording.correction(claim.kind))
    }
}

/// Reads an answer's claims about restart policies and judges each against what Docker Compose and the engine do and
/// the compose file the conversation shows.
public struct RestartClaimChecker: Sendable {
    public let reader: RestartClaimReader

    public init() {
        reader = RestartClaimReader()
    }

    /// What the answer and its context (the question, earlier turns) show.
    public func scene(for text: String, context: String = "") -> RestartScene {
        SceneReader.read(answer: text, context: context, earlier: nil)
    }

    public func claims(in text: String, context: String = "") -> [RestartClaim] {
        reader.claims(in: text, scene: scene(for: text, context: context))
    }

    public func judge(_ claim: RestartClaim) -> RestartFinding {
        RestartEvaluator().judge(claim)
    }

    public func check(_ text: String, context: String = "") -> RestartReport {
        check(text, context: context, earlier: nil).report
    }

    /// The problems compose has with a compose file's restart settings; `nil` when the text is not a compose file
    /// this reader follows.
    public func problems(in composeFile: String) -> [RestartProblemFinding]? {
        RestartProject.read(composeFile)?.problems
    }

    func check(_ text: String, context: String,
               earlier: RestartScene?) -> (report: RestartReport, scene: RestartScene) {
        let scene = SceneReader.read(answer: text, context: context, earlier: earlier)
        let findings = reader.claims(in: text, scene: scene).map(RestartEvaluator().judge)
        return (RestartReport(findings: findings), scene)
    }
}

/// Checks the answers of one conversation in turn: a compose file shown in an earlier answer still counts for a
/// later one, and a mistake stated again after it was flagged is marked as repeated.
public actor RestartLedger {
    public struct Statistics: Sendable, Hashable {
        public var reviews = 0
        public var claims = 0
        public var flagged = 0
        public var repeated = 0
    }

    public nonisolated let checker: RestartClaimChecker
    public private(set) var statistics = Statistics()
    private var scene: RestartScene?
    private var flaggedBefore: Set<String> = []

    public init(checker: RestartClaimChecker = RestartClaimChecker()) {
        self.checker = checker
    }

    public func review(_ text: String, context: String = "") -> RestartReport {
        let (report, scene) = checker.check(text, context: context, earlier: scene)
        self.scene = scene
        let findings = report.findings.map { finding in
            var marked = finding
            if finding.severity >= .caution, flaggedBefore.contains(finding.claim.repeatKey) {
                marked.isRepeated = true
            }
            return marked
        }
        let marked = RestartReport(findings: findings)
        flaggedBefore.formUnion(marked.flagged.map(\.claim.repeatKey))
        statistics.reviews += 1
        statistics.claims += marked.findings.count
        statistics.flagged += marked.flagged.count
        statistics.repeated += marked.repeatedCount
        return marked
    }

    /// Starts a new conversation.
    public func forget() {
        scene = nil
        flaggedBefore = []
    }
}

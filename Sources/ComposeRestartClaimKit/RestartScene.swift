/// What the conversation shows that decides what its services do: the last compose file.
public struct RestartScene: Sendable, Hashable {
    /// The last compose file shown.
    public internal(set) var project: RestartProject?
    /// The conversation is about restart policies at all.
    public internal(set) var aboutRestart = false
    /// The answer shows a compose file of its own.
    public internal(set) var answerShowsFile = false
    /// Problems in the answer's own last compose file, without those the question's file already has (an answer
    /// quotes the broken file to explain it).
    var answerProblems: [RestartProblemFinding] = []

    public init() {}
}

enum SceneReader {
    /// A fenced block that is a compose file: it has a top-level `services:` and none of the keys of Kubernetes
    /// manifests or CI workflows.
    static func isCompose(_ block: AnswerBlock) -> Bool {
        guard case .code = block.kind else { return false }
        let foreign = ["apiVersion:", "kind:", "jobs:", "on:", "steps:"]
        let topLevel = block.lines.filter { $0.first.map { !$0.isWhitespace } == true }
        return !topLevel.contains { line in foreign.contains { line.hasPrefix($0) } }
            && RestartProject.looksLikeCompose(block.text)
    }

    static let dockerWords = ["docker", "compose", "container", "containers", "docker-compose", "dockerd",
                              "restart:", "unless-stopped", "on-failure", "restart_policy"]
    static let restartWords = ["restart", "restarts", "restarted", "restarting", "restart_policy", "on-failure",
                               "unless-stopped", "--restart"]

    static let overrideWords = ["wins", "win", "precedence", "overrides", "overridden", "ignores", "ignored",
                                "priority", "both"]

    static func read(answer: String, context: String, earlier: RestartScene?) -> RestartScene {
        let projects = { (text: String) -> [RestartProject] in
            AnswerBlocks.split(text).filter(isCompose).compactMap { RestartProject.read($0.text) }
        }
        let answerProjects = projects(answer)
        let contextProjects = projects(context)
        var scene = RestartScene()
        scene.answerShowsFile = !answerProjects.isEmpty
        scene.project = (contextProjects + answerProjects).last ?? earlier?.project
        let shown = Set(contextProjects.flatMap(\.problems).map { "\($0.problem):\($0.subject):\($0.detail)" })
        let folded = Sentences.plain(answer + "\n" + context)
        // A file that sets both keys to show which one wins is an example, not a mistake.
        let explainsOverride = Words.containsAny(folded, ["restart_policy"])
            && Words.containsAny(folded, overrideWords)
        scene.answerProblems = (answerProjects.last?.problems ?? []).filter {
            !shown.contains("\($0.problem):\($0.subject):\($0.detail)")
                && !(explainsOverride && $0.problem == .restartOverridden)
        }
        let docker = !(answerProjects + contextProjects).isEmpty || Words.containsAny(folded, dockerWords)
        let restart = scene.project?.hasPolicies == true || Words.containsAny(folded, restartWords)
        scene.aboutRestart = earlier?.aboutRestart == true || docker && restart
        return scene
    }
}

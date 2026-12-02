/// Reads what an answer says one service of the conversation's file does after an exit, a stop or a daemon restart:
/// "`worker` comes back when it exits 0", "`api` stays down after a reboot".
enum BehaviourReader {
    /// A requirement or a wish is advice about the file, not what it does.
    static let adviceWords = ["must", "need to", "needs to", "has to", "have to", "should", "want", "make sure",
                              "ensure", "so that", "configure", "set up", "to get", "to make", "if you add",
                              "if you set", "if you change"]

    static func claims(_ scan: Scan, project: RestartProject) -> [RestartClaim.Kind] {
        guard !scan.clause.isInstruction, !Words.containsAny(scan.plain, adviceWords + Clause.hypotheticals),
              !RuleCues.has(scan, RuleCues.foreign + RuleCues.manualRestartWords) else { return [] }
        var names: [String] = []
        for code in scan.codes.map(\.code) where project.service(named: code) != nil && !names.contains(code) {
            names.append(code)
        }
        guard names.count == 1, let policy = project.service(named: names[0])?.policy,
              let event = event(scan), let actual = event.restarts(under: policy.name),
              let stated = stated(scan),
              !(event == .manualStop && stated && policy.name != .no && !RuleCues.undoesStopNow(scan)) else {
            return []
        }
        return [.behaviour(service: names[0], event: event, statedRestarts: stated, actualRestarts: actual,
                           policy: policy)]
    }

    static func event(_ scan: Scan) -> RestartEvent? {
        // A stop in another clause is about another container: "`api` comes back after a reboot, but a container
        // you stopped stays stopped".
        let stop = RuleCues.has(scan, RuleCues.manualStopWords)
        let daemon = RuleCues.daemonRestart(scan)
        let clean = RuleCues.has(scan, RuleCues.cleanExitWords)
        let failure = RuleCues.has(scan, RuleCues.failureWords)
        switch (stop, daemon) {
        case (true, true): return .stoppedThenDaemonRestart
        case (true, false): return .manualStop
        case (false, true): return .daemonRestart
        case (false, false): return clean == failure ? nil : clean ? .cleanExit : .failure
        }
    }

    /// Whether the clause says the container is started again: a restart verb, or a "stays stopped" turned round.
    static func stated(_ scan: Scan) -> Bool? {
        let restart = scan.match(RuleCues.restartPhrases)
        let stay = scan.match(RuleCues.stayPhrases)
        guard let found = Scan.earlier(restart, stay),
              let negated = scan.turned(at: found.position, words: found.phrase) else { return nil }
        let isRestart = restart?.position == found.position && restart?.phrase == found.phrase
        return isRestart != negated
    }
}

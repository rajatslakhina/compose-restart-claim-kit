/// Cues about how a policy is written and read: retry limits, backoff, validation, `deploy.restart_policy`, quoting,
/// `always` against `unless-stopped`, the default.
extension RuleCues {
    // MARK: Retry limits

    static let retryWords = ["max-retries", "max retries", "maximum retries", "retry count", "retry limit",
                             "retry cap", "number of retries", "maximum retry count", "max retry count", "retries",
                             "restart-count", "a limit", "limit the number", "cap the number", "maximum count",
                             "attempt limit", "number of attempts"]
    static let allowsPhrases = ["can take", "takes", "take", "accepts", "accept", "supports", "support",
                                "can be capped", "can cap", "can limit", "lets you cap", "lets you limit",
                                "also takes", "also accepts", "also supports", "works with", "work with",
                                "can be limited", "can also be capped", "allows", "can have", "also has"]
    static let onlyOnFailurePhrases = ["only works with", "only work with", "only with", "only for", "only applies to",
                                       "can only be used with", "only accepts", "only supports", "is only valid",
                                       "only valid", "only on-failure", "exclusive to", "specific to"]

    static func retryAlways(_ scan: Scan) -> Bool {
        has(scan, retryWords) && namesAlwaysLike(scan)
    }

    static func retryOnFailure(_ scan: Scan) -> Bool {
        has(scan, retryWords) && names(scan, .onFailure)
    }

    static let retryCues: [RuleCue] = [
        RuleCue(rule: .retryCountAnyPolicy, topic: retryAlways, phrases: allowsPhrases, excludes: foreign),
        RuleCue(rule: .retryCountOnFailureOnly, topic: retryOnFailure, phrases: onlyOnFailurePhrases,
                excludes: foreign)
    ]

    // MARK: Backoff

    static let loopWords = ["loop", "crash loop", "crash-loop", "restart-loop", "crashloop", "over and over",
                            "again and again", "repeatedly", "keeps crashing", "keeps failing", "endlessly",
                            "each time it crashes", "every time it crashes", "every time it fails",
                            "each time it fails", "crash-looping", "restart storm", "each time", "every time",
                            "between attempts", "between restarts", "attempts"]
    static let noDelayPhrases = ["no delay", "no backoff", "no back-off", "no pause", "no wait"]
    static let tightPhrases = ["without any delay", "without a delay", "without delay", "without backoff",
                               "without any backoff", "without a backoff", "without pausing", "as fast as possible",
                               "as fast as it can", "tight loop", "instantly every time", "immediately every time",
                               "every time immediately", "back to back", "back-to-back", "hammers", "floods",
                               "with zero delay", "at full speed", "immediately each time"]
    static let backoffPhrases = ["backoff", "back-off", "back off", "backs off", "doubles", "doubling",
                                 "increasing delay", "growing delay", "exponential", "longer delay", "waits longer",
                                 "longer each time", "slows down", "up to a minute", "up to one minute",
                                 "capped at a minute", "capped at one minute", "100 ms", "100ms", "100 milliseconds"]

    static func backoffTopic(_ scan: Scan) -> Bool {
        (namesAnyPolicy(scan) || scan.plain.contains("restart") || has(scan, ["crash loop", "crash-loop"]))
            && has(scan, loopWords)
    }

    static let backoffCues: [RuleCue] = [
        RuleCue(rule: .restartLoopNoDelay, topic: backoffTopic, phrases: noDelayPhrases, excludes: foreign,
                ownNegation: true),
        RuleCue(rule: .restartLoopNoDelay, topic: backoffTopic, phrases: tightPhrases, excludes: foreign),
        RuleCue(rule: .restartBackoff, topic: backoffTopic, phrases: backoffPhrases, excludes: foreign)
    ]

    // MARK: Which command catches an invalid policy

    static let configWords = ["docker compose config", "compose config", "docker-compose config", "config command"]
    static let badValueWords = ["typo", "typos", "misspelled", "misspelling", "misspelt", "invalid value",
                                "invalid policy", "invalid restart", "unknown policy", "unknown restart",
                                "bad value", "wrong value", "unknown restartpolicy", "invalid restartpolicy",
                                "bad restartpolicy", "wrong restartpolicy", "unknown policy strings",
                                "an invalid", "a wrong", "a bad", "mistake", "mistakes", "bogus", "a made-up"]
    static let catchesPhrases = ["catches", "catch", "will catch", "flags", "flag", "reports", "rejects", "refuses",
                                 "validates", "errors on", "complains", "warns", "shows an error", "shows the error",
                                 "prints an error", "fails on", "fails", "detects", "spots", "finds", "tells you",
                                 "points out", "errors out"]
    static let passesPhrases = ["accepts", "lets it through", "lets through", "passes", "only at up",
                                "only when you run", "only on up", "only fails at",
                                "only when the container is created", "only at creation", "only the engine",
                                "only when you start", "only at create", "only once you run"]

    /// `docker compose config` does refuse `restart: 3` or `restart: true` ("must be a string").
    static func namesConfig(_ scan: Scan) -> Bool {
        (has(scan, configWords) || scan.context.config) && !scan.codes.contains { span in
            let code = span.code.trimmed
            guard code.hasPrefix("restart:") else { return false }
            let value = code.dropFirst(8).trimmed
            return ProjectReader.booleans.contains(value) || Double(value) != nil || value.hasPrefix("[")
        }
    }

    static let configPolicyWords = ["restart", "policy", "on-failure", "unless-stopped", "always", "restartpolicy",
                                    "restartpolicies"]

    static func configTopic(_ scan: Scan) -> Bool {
        namesConfig(scan) && has(scan, badValueWords) && has(scan, configPolicyWords)
    }

    static let configExcludes = foreign + ["boolean", "number", "must be a string", "retries:", "max_attempts",
                                           "unknown key", "additional property", "indentation", "syntax",
                                           "compose up", "docker compose up", "compose create"]

    /// Without a word for a bad value, only a verb of validation counts: "`config` validates the restart policy".
    static let validatesPhrases = ["validates", "catches", "will catch", "catch", "rejects", "refuses", "fails on",
                                   "errors on", "complains about", "flags", "checks"]

    static func configPolicyTopic(_ scan: Scan) -> Bool {
        namesConfig(scan) && !has(scan, badValueWords) && has(scan, ["restartpolicy", "restartpolicies", "restart:",
                                                                     "restart value"])
    }

    static let configCues: [RuleCue] = [
        RuleCue(rule: .configCatchesBadPolicy, topic: configTopic, phrases: catchesPhrases, excludes: configExcludes),
        RuleCue(rule: .configCatchesBadPolicy, topic: configPolicyTopic, phrases: validatesPhrases,
                excludes: configExcludes),
        RuleCue(rule: .upCatchesBadPolicy, topic: configTopic, phrases: passesPhrases, excludes: configExcludes)
    ]

    // MARK: deploy.restart_policy

    /// A mention of the service's own `restart:` key, as opposed to `deploy.restart_policy`.
    static let serviceKeyWords = ["restart key", "restart field", "restart option", "restart setting",
                                  "restart attribute", "service-level restart", "top-level restart", "plain restart",
                                  "restart:", "restart: always", "restart: unless-stopped", "restart: on-failure",
                                  "restart: no"]

    static func serviceKeyPosition(_ scan: Scan) -> String.Index? {
        let span = scan.codes.first { span in
            let code = span.code.folded.trimmed
            return code == "restart" || code.hasPrefix("restart:") && !code.hasPrefix("restart_policy")
        }?.range.lowerBound
        let words = serviceKeyWords.compactMap { phrase in
            scan.anyPosition(of: [phrase]).flatMap { index in
                scan.plain[index...].hasPrefix("restart_policy") ? nil : index
            }
        }.min()
        return [span, words].compactMap(\.self).min()
    }

    static func deployPosition(_ scan: Scan) -> String.Index? {
        scan.anyPosition(of: ["restart_policy", "deploy"])
    }

    static func deployTopic(_ scan: Scan) -> Bool {
        (has(scan, ["restart_policy"]) || has(scan, ["deploy"]) && scan.plain.contains("restart")
            || has(scan, ["deploy section", "deploy key", "deploy block", "deploy:", "deploy settings"]))
            && serviceKeyPosition(scan) == nil && !has(scan, ["both", "the other", "either", "together"])
    }
    static let ignoredPhrases = ["only applies", "only apply", "only applied", "only used", "only honored",
                                 "only honoured", "only respected", "only works", "only takes effect", "is ignored",
                                 "are ignored", "gets ignored", "get ignored", "ignores", "ignore",
                                 "only works in swarm", "only work in swarm", "only applies to swarm",
                                 "only apply to swarm", "only for swarm", "only in swarm", "swarm only", "swarm-only",
                                 "only with docker stack deploy", "only with stack deploy", "only in swarm mode",
                                 "does nothing", "do nothing", "silently ignored", "only used by swarm",
                                 "only honored by swarm", "only honoured by swarm", "only respected by swarm",
                                 "only takes effect in swarm", "only matters in swarm", "only for docker stack",
                                 "is skipped", "are skipped"]
    static let noEffectPhrases = ["has no effect", "have no effect", "doesn't do anything", "does not do anything",
                                  "won't do anything", "no effect"]
    static let appliedPhrases = ["is applied", "are applied", "applies it", "applies", "honors", "honours",
                                 "is honored", "is honoured", "respects", "is respected", "takes effect", "maps to",
                                 "is mapped to", "is translated", "translates", "works outside swarm",
                                 "works without swarm", "uses it", "is used", "works with docker compose up",
                                 "sets the container's restart policy"]
    static let deployExcludes = foreign + ["delay", "window", "condition", "max_attempts", "parallelism",
                                           "update_config", "resources", "replicas", "placement", "limits",
                                           "reservations", "rollback_config", "is set", "are set", "is present"]

    static let deployCues: [RuleCue] = [
        RuleCue(rule: .deployIgnored, topic: deployTopic, phrases: ignoredPhrases, excludes: deployExcludes),
        RuleCue(rule: .deployIgnored, topic: deployTopic, phrases: noEffectPhrases, excludes: deployExcludes,
                ownNegation: true),
        RuleCue(rule: .deployApplied, topic: deployTopic, phrases: appliedPhrases, excludes: deployExcludes)
    ]

    // MARK: Quoting no

    static let quoteWords = ["quote", "quotes", "quoted", "unquoted", "quoting", "without quotes", "in quotes"]
    static let olderWords = ["yaml 1.1", "pyyaml", "docker-compose 1", "compose v1", "compose 1.x", "version 1",
                             "older", "old ", "legacy", "v1"]

    static func quotingTopic(_ scan: Scan) -> Bool {
        has(scan, quoteWords) && (scan.codes.contains { span in
            let code = span.code.folded.trimmed
            return code == "no" || code == "restart: no"
        } || has(scan, ["restart: no"]))
    }

    static let refusedPhrases = ["is read as false", "is parsed as false", "reads it as false", "parses it as false",
                                 "becomes false", "turns into false", "turns into a boolean", "becomes a boolean",
                                 "is a boolean", "is treated as false", "is treated as a boolean", "means false",
                                 "breaks", "fails", "is refused", "refuses", "errors", "throws an error",
                                 "gives an error", "is rejected", "rejects", "is invalid", "must be quoted",
                                 "has to be quoted", "needs to be quoted", "need to quote", "must quote",
                                 "have to quote", "needs quotes", "need quotes", "requires quotes",
                                 "is interpreted as false", "is interpreted as a boolean"]
    static let acceptedPhrases = ["works", "is fine", "is accepted", "accepts", "is read as the string",
                                  "stays a string", "is a string", "is read as a string", "is parsed as a string"]
    static let unneededPhrases = ["doesn't need quotes", "does not need quotes", "doesn't need to be quoted",
                                  "does not need to be quoted", "no need to quote", "don't need to quote",
                                  "don't need quotes", "needn't be quoted", "doesn't have to be quoted"]

    static let quotingCues: [RuleCue] = [
        RuleCue(rule: .unquotedNoRefused, topic: quotingTopic, phrases: refusedPhrases, excludes: olderWords),
        RuleCue(rule: .unquotedNoAccepted, topic: quotingTopic, phrases: acceptedPhrases, excludes: olderWords),
        RuleCue(rule: .unquotedNoAccepted, topic: quotingTopic, phrases: unneededPhrases, excludes: olderWords,
                ownNegation: true)
    ]

    // MARK: always against unless-stopped

    static func sameTopic(_ scan: Scan) -> Bool {
        names(scan, .always) && names(scan, .unlessStopped)
    }

    static let samePhrases = ["are the same", "is the same as", "are identical", "is identical to",
                              "behave the same", "behaves the same", "behave identically", "same thing",
                              "same behavior", "same behaviour", "are equivalent", "is equivalent to",
                              "interchangeable", "work the same", "works the same", "do the same", "does the same"]
    static let noDifferencePhrases = ["no difference", "no real difference", "makes no difference",
                                      "doesn't matter which", "does not matter which"]
    static let differPhrases = ["the difference", "differ", "differs", "the only difference", "differ only",
                                "is different", "are different", "behave differently", "behaves differently"]

    static let sameCues: [RuleCue] = [
        RuleCue(rule: .alwaysSameAsUnlessStopped, topic: sameTopic, phrases: samePhrases, excludes: foreign),
        RuleCue(rule: .alwaysSameAsUnlessStopped, topic: sameTopic, phrases: noDifferencePhrases, excludes: foreign,
                ownNegation: true),
        RuleCue(rule: .alwaysDiffersFromUnlessStopped, topic: sameTopic, phrases: differPhrases, excludes: foreign)
    ]

    // MARK: The default

    static let defaultWords = ["by default", "default", "out of the box", "without a restart policy",
                               "without any restart policy", "if you don't set", "if you do not set",
                               "unless you set", "without restart:", "without a restart:", "without setting",
                               "leave restart: out", "leave out restart:", "omit restart:", "omitting restart:",
                               "restart: is omitted", "restart: is left out", "no restart:", "leave it out",
                               "leave the restart: key out"]
    static let defaultIsPhrases = ["default is always", "default is unless-stopped", "default is on-failure",
                                   "defaults to always", "defaults to unless-stopped", "defaults to on-failure",
                                   "default policy is always", "default policy is unless-stopped",
                                   "default policy is on-failure", "default restartpolicy is always",
                                   "default restartpolicy is unless-stopped",
                                   "default restartpolicy is on-failure", "falls back to always",
                                   "falls back to unless-stopped", "falls back to on-failure", "uses always",
                                   "uses unless-stopped", "uses on-failure", "applies always", "applies on-failure",
                                   "applies unless-stopped"]
    static let defaultNoPhrases = ["default is no", "defaults to no", "default policy is no",
                                   "default restartpolicy is no", "default is to not restart",
                                   "default is not to restart", "default is never", "falls back to no"]

    static func plainDefault(_ scan: Scan) -> Bool {
        has(scan, defaultWords) && has(scan, ["container", "containers", "docker", "compose", "service", "services"])
            && !RestartPolicyName.allCases.contains { names(scan, $0) } && !has(scan, ["restart_policy", "deploy"])
    }

    static func defaultTopic(_ scan: Scan) -> Bool {
        (has(scan, defaultWords) || scan.context.noPolicy) && !has(scan, ["restart_policy", "deploy", "condition"])
    }

    static let defaultExcludes = foreign + manualStopWords + daemonWords + comparisons + manualRestartWords
        + ["after", "once you", "when you set", "with"]

    static let defaultCues: [RuleCue] = [
        RuleCue(rule: .defaultRestarts, topic: plainDefault, phrases: restartPhrases, excludes: defaultExcludes),
        RuleCue(rule: .defaultNo, topic: plainDefault, phrases: stayPhrases, excludes: defaultExcludes),
        RuleCue(rule: .defaultRestarts, topic: defaultTopic, phrases: defaultIsPhrases, excludes: foreign),
        RuleCue(rule: .defaultNo, topic: defaultTopic, phrases: defaultNoPhrases, excludes: foreign)
    ]
}

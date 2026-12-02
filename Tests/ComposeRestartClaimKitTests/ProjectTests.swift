@testable import ComposeRestartClaimKit
import Testing

@Suite("Compose file restart settings")
struct ProjectTests {
    func problems(_ service: String) -> [RestartProblemFinding] {
        checker.problems(in: "services:\n  app:\n    image: x\n" + service) ?? []
    }

    func policy(_ service: String) -> RestartPolicy?? {
        RestartProject.read("services:\n  app:\n    image: x\n" + service)?.service(named: "app")?.policy
    }

    @Test func policies() {
        #expect(policy("") == RestartPolicy(name: .no))
        #expect(policy("    restart: no\n") == RestartPolicy(name: .no))
        #expect(policy("    restart: \"no\"\n") == RestartPolicy(name: .no))
        #expect(policy("    restart:\n") == RestartPolicy(name: .no))
        #expect(policy("    restart: \"\"\n") == RestartPolicy(name: .no))
        #expect(policy("    restart: on-failure:3\n") == RestartPolicy(name: .onFailure, maxRetries: 3))
        #expect(policy("    deploy:\n      restart_policy:\n        condition: any\n") == RestartPolicy(name: .always))
        #expect(policy("    deploy:\n      restart_policy:\n        condition: none\n        max_attempts: 2\n")
            == RestartPolicy(name: .no))
        #expect(policy("    deploy:\n      restart_policy:\n        delay: 5s\n") == .some(nil))
        #expect(policy("    restart: sometimes\n") == .some(nil))
        #expect(RestartPolicy(name: .onFailure, maxRetries: 2).written == "on-failure:2")
    }

    @Test func refused() {
        #expect(problems("    restart: sometimes\n").map(\.problem) == [.invalidPolicy])
        #expect(problems("    restart: Always\n").map(\.problem) == [.invalidPolicy])
        #expect(problems("    restart: always:3\n").map(\.problem) == [.retryCountNotOnFailure])
        #expect(problems("    restart: on-failure:-1\n").map(\.problem) == [.negativeRetryCount])
        #expect(problems("    restart: on-failure:abc\n").map(\.problem) == [.nonNumericRetryCount])
        #expect(policy("    restart: on-failure:abc\n") == RestartPolicy(name: .onFailure))
        #expect(problems("    restart: true\n").map(\.problem) == [.restartNotString])
        #expect(problems("    restart: 3\n").map(\.problem) == [.restartNotString])
        #expect(problems("    restart: \"true\"\n").map(\.problem) == [.invalidPolicy])
        #expect(problems("    restart: [always]\n").map(\.problem) == [.restartNotString])
        #expect(problems("    deploy:\n      restart_policy:\n        condition: on-failure\n        retries: 3\n")
            .map(\.problem) == [.deployUnknownKey])
        #expect(problems("    deploy:\n      restart_policy:\n        max_attempts: three\n").map(\.problem)
            == [.deployMaxNotInteger])
        #expect(problems("    deploy:\n      restart_policy:\n        max_attempts: 2\n").map(\.problem)
            == [.retryCountNotOnFailure])
        #expect(problems("    deploy:\n      restart_policy:\n        condition: on_failure\n").map(\.problem)
            == [.invalidPolicy])
        #expect(problems("    deploy:\n      restart_policy:\n        condition: any\n        max_attempts: 2\n")
            .map(\.problem) == [.retryCountNotOnFailure])
        let overridden = problems("    restart: always\n    deploy:\n      restart_policy:\n        condition: none\n")
        #expect(overridden.map(\.problem) == [.restartOverridden])
        #expect(overridden.first?.isCaution == true)
        #expect(problems("    restart: always\n    deploy:\n      restart_policy:\n        condition: any\n").isEmpty)
        #expect(checker.problems(in: "name: x") == nil)
        #expect(problems("    deploy:\n      restart_policy: any\n").isEmpty)
        #expect(problems("    deploy:\n      restart_policy:\n        condition: [any]\n").first?.detail
            == "condition: a list")
        #expect(problems("    deploy:\n      restart_policy:\n        max_attempts: [2]\n").first?.detail == "a list")
    }

    @Test func wording() {
        for problem in RestartProblem.allCases {
            let file = RestartProblemFinding(problem: problem, subject: "app", line: 4, detail: "always -> no")
            let prose = RestartProblemFinding(problem: problem, subject: "", line: 0, detail: "always:5")
            #expect(!Wording.problem(file).isEmpty && !Wording.problem(prose).isEmpty)
            #expect(Wording.correction(.problem(file)) == Wording.problem(file))
        }
    }

    @Test func answerFiles() {
        let answer = """
        Use this:

        ```yaml
        services:
          app:
            image: x
            restart: always:3
        ```
        """
        #expect(verdict(answer, context: "How do I restart my container?") == .wrong)
        #expect(verdict(answer, context: "Is this right?\n\n```yaml\nservices:\n  app:\n    image: x\n"
            + "    restart: always:3\n```") == .noClaims)
        let caution = "```yaml\nservices:\n  app:\n    image: x\n    restart: always\n    deploy:\n"
            + "      restart_policy:\n        condition: none\n```"
        #expect(verdict(caution, context: "Restart my container?") == .caution)
        #expect(verdict("```yaml\nkind: Pod\nservices:\n  a:\n    restart: always:3\n```", context: "restart?")
            == .noClaims)
    }

    @Test func prosePolicies() {
        #expect(kinds("Set `restart: always:5` to limit restarts.", context: "docker restart?")
            == [.problem(RestartProblemFinding(problem: .retryCountNotOnFailure, subject: "", line: 0,
                                               detail: "always:5"))])
        #expect(kinds("Run it with `--restart=sometimes`.", context: "docker restart?").count == 1)
        #expect(kinds("`restart: always:5` is wrong.", context: "docker restart?").isEmpty)
        #expect(kinds("Set `restart: on-failure:5`.", context: "docker restart?").isEmpty)
        #expect(kinds("Set `restart: true` under the dependency.", context: "docker restart?").isEmpty)
    }
}

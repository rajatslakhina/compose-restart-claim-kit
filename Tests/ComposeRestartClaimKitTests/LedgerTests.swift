@testable import ComposeRestartClaimKit
import Testing

@Suite("Ledger and scene")
struct LedgerTests {
    @Test func repeatedMistakes() async {
        let ledger = RestartLedger()
        let first = await ledger.review("`worker` comes back when it exits with code 0.", context: fileQuestion)
        #expect(first.verdict == .wrong && first.repeatedCount == 0)
        let second = await ledger.review("Again: `worker` comes back when it exits with code 0.")
        #expect(second.repeatedCount == 1)
        #expect(second.summary == "wrong: 1 claim(s), 1 wrong, 0 caution")
        let stats = await ledger.statistics
        #expect(stats.reviews == 2 && stats.claims == 2 && stats.flagged == 2 && stats.repeated == 1)
        await ledger.forget()
        let after = await ledger.review("`worker` comes back when it exits with code 0.")
        #expect(after.verdict == .noClaims)
        #expect(ledger.checker.claims(in: "x").isEmpty)
    }

    @Test func scenes() {
        #expect(!checker.scene(for: "It comes back.").aboutRestart)
        #expect(checker.scene(for: "Docker restarts it.").aboutRestart)
        #expect(checker.scene(for: "x", context: fileQuestion).project?.hasPolicies == true)
        #expect(RestartProject.read("services:\n  a:\n    image: x\n")?.hasPolicies == false)
        let finding = checker.judge(RestartClaim(kind: .rule(.defaultNo, affirmed: true), sentence: "s"))
        #expect(finding.severity == .holds && finding.correction == nil)
        #expect(RestartFinding.Severity.holds < .wrong)
        #expect(RestartReport(findings: []).verdict == .noClaims)
        #expect(verdict("The default restart policy is `no`.") == .verified)
        #expect(RestartEvent.allCases.allSatisfy { !$0.phrase.isEmpty })
    }

    @Test func afterUnshownChange() {
        #expect(kinds("`worker` comes back when it exits with code 0.", context: fileQuestion).count == 1)
        #expect(kinds("Now `worker` comes back when it exits with code 0.", context: fileQuestion).isEmpty)
        let answerFile = "Then `app` comes back when it exits 0.\n\n```yaml\nservices:\n  app:\n    image: x\n"
            + "    restart: on-failure\n```"
        #expect(kinds(answerFile, context: "restart?").count == 1)
        #expect(kinds("Then `app` comes back when it exits 0.", context: "restart?\n\n```yaml\nservices:\n  app:\n"
            + "    image: x\n    restart: on-failure\n```").isEmpty)
    }
}

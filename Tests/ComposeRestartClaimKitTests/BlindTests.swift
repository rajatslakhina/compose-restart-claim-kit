@testable import ComposeRestartClaimKit
import Foundation
import Testing

/// Answer sets written blind (by agents that saw the facts, not the code). Sets 1 and 2 were measured before any
/// tuning (2 of 40 and 0 of 30 correct answers flagged, 5 of 10 wrong caught in each) and then used for tuning; sets 3,
/// 4 and 5 were each written after the fixes before them and measured once (3, 4 and 3 of 40 flagged), then used too.
@Suite("Blind answer sets")
struct BlindTests {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }

    static func load(_ name: String) throws -> [Item] {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Blind"))
        return try JSONDecoder().decode([Item].self, from: Data(contentsOf: url))
    }

    func verdicts(_ name: String) throws -> [String: [RestartReport.Verdict]] {
        var found: [String: [RestartReport.Verdict]] = [:]
        for item in try Self.load(name) {
            found[item.kind, default: []].append(checker.check(item.answer, context: item.question).verdict)
        }
        return found
    }

    static func flagged(_ verdicts: [RestartReport.Verdict]?) -> Int {
        (verdicts ?? []).filter { $0 == .wrong || $0 == .caution }.count
    }

    @Test func setOne() throws {
        let found = try verdicts("set1")
        #expect(Self.flagged(found["correct"]) == 0)
        #expect(Self.flagged(found["wrong"]) == 10)
        #expect(found["other"]?.allSatisfy { $0 == .noClaims } == true)
    }

    @Test func setTwo() throws {
        let found = try verdicts("set2")
        #expect(Self.flagged(found["correct"]) == 0)
        #expect(Self.flagged(found["wrong"]) == 10)
    }

    /// Measured once at 3 of 40 correct flagged and 6 of 10 caught; the precision fixes it led to make it a tuning
    /// set too. The one miss claims compose prints a warning when it overrides `restart:`, which no rule reads.
    @Test func setThree() throws {
        let found = try verdicts("set3")
        #expect(Self.flagged(found["correct"]) == 0)
        #expect(Self.flagged(found["wrong"]) == 9)
        #expect(found["neighbour"]?.allSatisfy { $0 == .noClaims } == true)
    }

    /// Measured once at 4 of 40 correct flagged and 6 of 10 caught; three false flags read
    /// "`always` brings back a container you stopped" as a manual-stop claim where the answer meant a daemon restart.
    /// After the fix it is a tuning set: misses are "the `:3` puts no limit on restarts" and a policy named by pronoun.
    /// The last set, written after every fix above and measured once: 3 of 40 correct flagged, 7 of 10 caught, 0 of
    /// 10 neighbour answers read. The three false flags were structural ("daemon startup" not read as a daemon
    /// restart, the precedence subject taken from the first key named, a concession read as a claim) and were fixed.
    @Test func setFive() throws {
        let found = try verdicts("set5")
        #expect(Self.flagged(found["correct"]) == 0)
        #expect(Self.flagged(found["wrong"]) == 7)
        #expect(found["neighbour"]?.allSatisfy { $0 == .noClaims } == true)
    }

    @Test func setFour() throws {
        let found = try verdicts("set4")
        #expect(Self.flagged(found["correct"]) == 0)
        #expect(Self.flagged(found["wrong"]) == 8)
        #expect(found["neighbour"]?.allSatisfy { $0 == .noClaims } == true)
    }
}

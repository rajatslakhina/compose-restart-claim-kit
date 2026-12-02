@testable import ComposeRestartClaimKit
import Foundation
import Testing

/// Every `docker compose config` / `create` case of the oracle (Compose 2.32.4, Engine 27.4) against the reader.
@Suite("Oracle parity")
struct ParityTests {
    struct Policy: Decodable {
        let Name: String // swiftlint:disable:this identifier_name
        let MaximumRetryCount: Int // swiftlint:disable:this identifier_name
    }

    struct Case: Decodable {
        let `case`: String
        let yaml: String
        let config_ok: Bool // swiftlint:disable:this identifier_name
        let create_ok: Bool? // swiftlint:disable:this identifier_name
        let inspect: Policy?
        let warned: Bool?
    }

    static let base = "services:\n  app:\n    image: alpine:3.20\n    pull_policy: never\n    command: [\"true\"]\n"
    static let configRefusals: Set<RestartProblem> = [.restartNotString, .deployUnknownKey, .deployMaxNotInteger]
    static let createRefusals: Set<RestartProblem> = [.invalidPolicy, .retryCountNotOnFailure, .negativeRetryCount]
    static let accepted: Set<RestartProblem> = [.nonNumericRetryCount, .restartOverridden]

    @Test func everyCase() throws {
        let url = try #require(Bundle.module.url(forResource: "config", withExtension: "json", subdirectory: "Oracle"))
        let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: url))
        #expect(cases.count == 41)
        for item in cases {
            let project = RestartProject.read(Self.base + item.yaml)
            let problems = Set((project?.problems ?? []).map(\.problem))
            if !item.config_ok {
                #expect(project == nil || !problems.isDisjoint(with: Self.configRefusals), "\(item.case)")
            } else if item.create_ok == false {
                #expect(!problems.isDisjoint(with: Self.createRefusals), "\(item.case)")
            } else {
                #expect(problems.isSubset(of: Self.accepted), "\(item.case)")
                let policy = project?.service(named: "app")?.policy
                // Overriding `restart:` with `deploy.restart_policy` prints no warning.
                #expect(item.warned == false || item.yaml.isEmpty || !item.case.hasPrefix("both"), "\(item.case)")
                // Without `condition` the engine gives `no` and the docs say `any`: the reader does not judge.
                guard let policy else {
                    #expect(item.yaml.contains("restart_policy") && !item.yaml.contains("condition"), "\(item.case)")
                    continue
                }
                #expect(policy.name.rawValue == item.inspect?.Name, "\(item.case)")
                #expect(policy.maxRetries == item.inspect?.MaximumRetryCount, "\(item.case)")
            }
        }
    }
}

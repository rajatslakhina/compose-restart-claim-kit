@testable import ComposeRestartClaimKit
import Testing

@Suite("Claims about the file's services")
struct FileBoundTests {
    func behaviour(_ text: String) -> (event: RestartEvent, stated: Bool, actual: Bool)? {
        for case let .behaviour(_, event, stated, actual, _) in kinds(text) { return (event, stated, actual) }
        return nil
    }

    @Test func events() {
        #expect(behaviour("`worker` comes back when it exits with code 0.")! == (.cleanExit, true, false))
        #expect(behaviour("`worker` is restarted when it crashes.")! == (.failure, true, true))
        #expect(behaviour("`web` stays stopped if it exits with code 0.")! == (.cleanExit, false, true))
        #expect(behaviour("`job` is restarted when it crashes.")! == (.failure, true, false))
        #expect(behaviour("`batch` restarts when it exits with code 0.")! == (.cleanExit, true, false))
        #expect(behaviour("`api` comes back after a reboot.")! == (.daemonRestart, true, true))
        #expect(behaviour("`web` comes back right away after you stop it with `docker stop`.")!
            == (.manualStop, true, false))
        #expect(behaviour("`web` comes back after you stop it with `docker stop`.") == nil)
        #expect(behaviour("`job` comes back after you stop it with `docker stop`.")! == (.manualStop, true, false))
        #expect(behaviour("`web` comes back after a reboot even if you stopped it with `docker stop`.")!
            == (.stoppedThenDaemonRestart, true, true))
        #expect(behaviour("`api` does not come back after a reboot if you stopped it with `docker stop`.")!
            == (.stoppedThenDaemonRestart, false, false))
    }

    @Test func quiet() {
        #expect(behaviour("`worker` comes back after a reboot.") == nil)
        #expect(kinds("After a reboot things differ. `web` comes back after you stop it with `docker stop`.").isEmpty)
        #expect(kinds("After a reboot things differ. `web` comes back right away after `docker stop`.").count == 1)
        #expect(behaviour("`worker` should come back when it crashes.") == nil)
        #expect(behaviour("`worker` and `web` come back when they crash.") == nil)
        #expect(behaviour("`worker` does something when it exits.") == nil)
        #expect(behaviour("`worker` runs when it exits with code 0 or crashes.") == nil)
        #expect(behaviour("If you change `worker` to `always`, it comes back when it exits with code 0.") == nil)
        #expect(behaviour("`worker` is not healthy, and it restarts.") == nil)
    }

    @Test func wording() {
        let report = checker.check("`api` stays stopped after a reboot.", context: fileQuestion)
        #expect(report.verdict == .wrong)
        #expect(report.corrections.first?.contains("(Docker docs.)") == true)
        let other = checker.check("`job` is restarted when it crashes.", context: fileQuestion)
        #expect(other.corrections.first?.contains("stays stopped") == true)
    }
}

@testable import ComposeRestartClaimKit
import Testing

@Suite("Rules")
struct RuleTests {
    @Test func exitCodes() {
        #expect(rules("With `restart: on-failure`, Docker restarts the container even when it exits with code 0.")
            == [.onFailureRestartsCleanExit: true])
        #expect(rules("With `restart: on-failure`, a container that exits with code 0 stays stopped.")
            == [.onFailureRestartsCleanExit: false])
        #expect(rules("The `on-failure` policy restarts the container only when it exits with a non-zero code.")
            == [.onFailureRestartsCleanExit: false])
        #expect(rules("`on-failure` restarts the container regardless of the exit code.")
            == [.onFailureRestartsCleanExit: true])
        #expect(rules("`on-failure` only restarts it when it crashes.") == [.onFailureRestartsCleanExit: false])
        #expect(rules("`restart: always` restarts the container even if it exits cleanly with code 0.")
            == [.alwaysIgnoresCleanExit: false])
        #expect(rules("`restart: always` only restarts the container when it crashes.")
            == [.alwaysIgnoresCleanExit: true])
        #expect(rules("With `unless-stopped`, a container that exits with code 0 is not restarted.")
            == [.alwaysIgnoresCleanExit: true])
        #expect(rules("`docker run --restart=always` restarts the container even after a clean exit.")
            == [.alwaysIgnoresCleanExit: false])
        #expect(rules("`restart: always` restarts the container whatever the exit code.")
            == [.alwaysIgnoresCleanExit: false])
        #expect(rules("The `always` policy restarts it only on failure.") == [.alwaysIgnoresCleanExit: true])
        #expect(rules("Unlike `always`, `on-failure` restarts only on a non-zero exit.").isEmpty)
        #expect(rules("A clean exit won't restart it, even though `restart: always` is in the file.").isEmpty)
    }

    @Test func manualStops() {
        #expect(rules("If you stop the container with `docker stop`, `restart: always` brings it back immediately.")
            == [.manualStopRestarts: true])
        #expect(rules("A container stopped with `docker compose stop` stays stopped, even with `restart: always`.")
            == [.manualStopRestarts: false])
        #expect(rules("After `docker compose down` the restart policy brings the containers back.")
            == [.manualStopRestarts: true])
        #expect(rules("After `docker stop`, run `docker start` and the `always` policy restarts it again.").isEmpty)
        #expect(rules("`docker compose down` removes the containers, so `restart: always` cannot bring them back.")
            .isEmpty)
        #expect(rules("After a reboot `always` comes back. `always` brings it back even after `docker stop`.").isEmpty)
        #expect(rules("`always` brings back a container you stopped with `docker stop`.").isEmpty)
        #expect(rules("By default, `docker compose restart` restarts all services.").isEmpty)
        #expect(rules("The worker in the container retries the request every time with no delay.").isEmpty)
        #expect(rules("`docker compose config` rejects `restart: 3`.").isEmpty)
        #expect(rules("After a reboot `always` comes back. `always` brings it back right away after `docker stop`.")
            == [.manualStopRestarts: true])
        #expect(rules("After a reboot things change. `unless-stopped` brings it back after `docker stop`.")
            == [.manualStopRestarts: true])
    }

    @Test func daemonRestarts() {
        #expect(rules("With `restart: unless-stopped`, a container you stopped with `docker stop` comes back when "
            + "the Docker daemon restarts.") == [.unlessStoppedReturnsAfterReboot: true])
        #expect(rules("With `restart: unless-stopped`, a container you stopped manually stays stopped even after a "
            + "reboot.") == [.unlessStoppedReturnsAfterReboot: false])
        #expect(rules("`unless-stopped` keeps your database running across reboots unless you stop it.").isEmpty)
        #expect(rules("You stopped it with `docker stop`, but with `unless-stopped` it comes back after a reboot.")
            == [.unlessStoppedReturnsAfterReboot: true])
    }

    @Test func retryLimits() {
        #expect(rules("You can cap `always` with a retry count.") == [.retryCountAnyPolicy: true])
        #expect(rules("`unless-stopped` does not take a retry count.") == [.retryCountAnyPolicy: false])
        #expect(rules("The retry count only works with `on-failure`.") == [.retryCountAnyPolicy: false])
    }

    @Test func backoff() {
        #expect(rules("When the container keeps crashing, Docker restarts it in a tight loop.")
            == [.restartLoopNoDelay: true])
        #expect(rules("In a crash loop, the restart policy applies no delay between restarts.")
            == [.restartLoopNoDelay: true])
        #expect(rules("In a crash loop, Docker backs off, doubling the delay up to a minute.")
            == [.restartLoopNoDelay: false])
    }

    @Test func validation() {
        #expect(rules("`docker compose config` will catch a typo in the restart policy.")
            == [.configCatchesBadPolicy: true])
        #expect(rules("`docker compose config` does not catch an invalid restart policy.")
            == [.configCatchesBadPolicy: false])
        #expect(rules("`docker compose config` passes a typo in `restart:`, and only `up` fails.")
            == [.configCatchesBadPolicy: false])
        #expect(rules("`docker compose config` catches a typo in the indentation of `restart`.").isEmpty)
    }

    @Test func deploySection() {
        #expect(rules("`deploy.restart_policy` is ignored by `docker compose up`; it only works in Swarm.")
            == [.deployIgnored: true])
        #expect(rules("The `deploy` restart settings have no effect without Swarm.") == [.deployIgnored: true])
        #expect(rules("Docker Compose v2 applies `deploy.restart_policy` to the container.")
            == [.deployIgnored: false])
        #expect(rules("Compose ignores `delay` and `window` in `deploy.restart_policy`.").isEmpty)
        #expect(verdict("`deploy.restart_policy` is ignored outside Swarm.") == .caution)
    }

    @Test func precedence() {
        #expect(rules("If both are set, `restart:` takes precedence over `deploy.restart_policy`.")
            == [.restartBeatsDeploy: true])
        #expect(rules("`restart: always` is overridden by `deploy.restart_policy` when both are set.")
            == [.restartBeatsDeploy: false])
        #expect(rules("`deploy.restart_policy` is ignored when the `restart` key is set.")
            == [.restartBeatsDeploy: true])
        #expect(rules("When both are set, `deploy.restart_policy` wins.") == [.restartBeatsDeploy: false])
        #expect(rules("`restart:` does not override `deploy.restart_policy`.") == [.restartBeatsDeploy: false])
        #expect(rules("Set `restart: always` and remove `deploy.restart_policy`.").isEmpty)
        #expect(rules("The `restart` key wins.").isEmpty)
        #expect(rules("Its `deploy.restart_policy` gives it `always` and its `restart: \"no\"` is ignored.")
            == [.restartBeatsDeploy: false])
    }

    @Test func quotingNo() {
        #expect(rules("YAML reads unquoted `restart: no` as false and compose refuses it.")
            == [.unquotedNoRefused: true])
        #expect(rules("Unquoted `restart: no` works fine in Docker Compose v2.") == [.unquotedNoRefused: false])
        #expect(rules("The `no` doesn't need quotes in `restart: no`.") == [.unquotedNoRefused: false])
        #expect(rules("Unquoted `web.restart: no` works fine with `docker compose`.") == [.unquotedNoRefused: false])
        #expect(rules("In YAML 1.1 an unquoted `no` is read as false.").isEmpty)
        #expect(verdict("Unquoted `no` is read as false, so quote it.") == .caution)
    }

    @Test func alwaysAgainstUnlessStopped() {
        #expect(rules("`always` and `unless-stopped` are the same.") == [.alwaysSameAsUnlessStopped: true])
        #expect(rules("There is no difference between `always` and `unless-stopped`.")
            == [.alwaysSameAsUnlessStopped: true])
        #expect(rules("The difference between `always` and `unless-stopped` shows up after a daemon restart.")
            == [.alwaysSameAsUnlessStopped: false])
    }

    @Test func defaults() {
        #expect(rules("By default, Docker restarts containers that crash.") == [.defaultRestarts: true])
        #expect(rules("By default, Docker does not restart a container that exits.") == [.defaultRestarts: false])
        #expect(rules("By default a crashed container stays stopped.") == [.defaultRestarts: false])
        #expect(rules("The default restart policy is `no`.") == [.defaultRestarts: false])
        #expect(rules("The default restart policy is always.") == [.defaultRestarts: true])
        #expect(rules("`backup` has no `restart:` key, so Compose falls back to `on-failure`.")
            == [.defaultRestarts: true])
    }

    @Test func pairs() {
        for rule in RestartRule.allCases {
            #expect(rule.opposite.opposite == rule)
            #expect(rule.holds != rule.opposite.holds)
            #expect(rule.canonical(affirmed: true).0.holds == false)
            #expect(!rule.correction.isEmpty)
        }
        #expect(RestartRule.deployIgnored.isCaveat && !RestartRule.defaultRestarts.isCaveat)
    }

    @Test func quietOnOtherTopics() {
        let quiet = [
            "Docker does not restart an unhealthy container, even with `restart: always`.",
            "With `restart: true` under `depends_on`, `docker compose restart db` also restarts `web`.",
            "`docker compose restart` restarts the containers but does not pick up changes to `compose.yaml`.",
            "In Kubernetes, `restartPolicy: Always` restarts the pod's containers when they exit.",
            "A systemd unit with `Restart=always` restarts the service when it exits.",
            "`Restart=always` restarts the unit even after a clean exit.",
            "In Swarm, `docker service create --restart-condition on-failure` restarts failed tasks.",
            "pm2 restarts your Node app when it crashes.",
            "Use `restart: unless-stopped` for long-running services like databases.",
            "Would `on-failure` restart it when it exits with code 0?",
            "> `on-failure` restarts the container even when it exits with code 0.",
            "Don't confuse these:\n- `on-failure` restarts the container even when it exits with code 0.",
            "In a regex, `[a-z]+` matches `abc` every time, and `compactMap` ignores `nil` values.",
            "npm reads `~1.2` as a range that matches `1.2.5`, so it restarts nothing.",
            "An Erlang supervisor restarts a crashed child process with its one_for_one strategy.",
            "iOS relaunches a background app after it crashes only if the system needs it.",
            "Use `git restore` to bring back a file you deleted by mistake."
        ]
        for text in quiet { #expect(kinds(text).isEmpty, "\(text)") }
    }
}

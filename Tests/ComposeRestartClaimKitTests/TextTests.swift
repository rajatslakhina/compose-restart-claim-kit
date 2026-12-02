@testable import ComposeRestartClaimKit
import Testing

@Suite("Text helpers")
struct TextTests {
    @Test func words() {
        #expect(Words.contains("it runs, run it", "run"))
        #expect(!Words.contains("rerun", "run"))
        #expect(Words.contains("a `&&` b", "`&&`"))
        #expect(!Words.isWord(nil))
    }

    @Test func blocksAndSentences() {
        let blocks = AnswerBlocks.split("Intro.\n```yaml\na: 1\n```\nMiddle.\n~~~\nopen")
        #expect(blocks.count == 4)
        #expect(blocks[1].kind == .code(info: "yaml") && blocks[1].text == "a: 1")
        #expect(Sentences.split(["It runs `app.js`. Then e.g. this! Done?", "", "Last"])
            == ["It runs `app.js`.", "Then e.g. this!", "Done?", "Last"])
        #expect(Sentences.codeSpans("a `b` c `d`") == ["b", "d"])
        #expect(Sentences.clauses("`a; b` runs, but `c` is fine; d") == ["`a; b` runs", "`c` is fine", "d"])
        #expect(Sentences.negationCount("it doesn't and won't, not never") == 4)
    }

    @Test func clauses() {
        let clause = Clause("Note that also `$$HOME` is set")
        #expect(clause.text == "`$$HOME` is set")
        #expect(Clause("Use `sh -c`").isInstruction)
        #expect(!Clause("It runs").isInstruction)
        #expect(Clause("If it fails, use `x`").isInstruction)
        #expect(!Clause("If it fails, compose stops").isInstruction)
    }

    @Test func quotesAndAsides() {
        #expect(RestartClaimReader.unquoted("It says \"`a` waits\" here") == "It says  here")
        #expect(RestartClaimReader.unquoted("It's \"open") == "It's \"open")
        #expect(RestartClaimReader.unquoted("the services\u{2019}") == "the services\u{2019}")
        #expect(RestartClaimReader.withoutAsides("a (b `(c)` d) e") == "a  e")
        #expect(RestartClaimReader.withoutAsides("a (b") == "a (b")
        #expect(RestartClaimReader.withoutAsides("x) y") == "x) y")
        #expect(kinds("`worker` (unlike `web`) comes back when it exits with code 0.")
            == [.behaviour(service: "worker", event: .cleanExit, statedRestarts: true, actualRestarts: false,
                           policy: RestartPolicy(name: .onFailure))])
    }

    @Test func listMarkers() {
        #expect(RestartClaimReader.withoutMarker("1. Compose mounts it") == "Compose mounts it")
        #expect(RestartClaimReader.withoutMarker("- item") == "item")
        #expect(RestartClaimReader.withoutMarker("1.5 GB") == "1.5 GB")
        #expect(RestartClaimReader.withoutMarker("plain") == "plain")
        #expect(kinds("Notes:\n- `on-failure` restarts the container even when it exits with code 0.").count == 1)
        #expect(ComposeNode.list([]).text == nil)
        #expect(RestartClaimReader.clauses("It reads: `always`") == ["It reads", "`always`"])
        #expect(RestartClaimReader.clauses("`no`: never restarts") == ["`no`: never restarts"])
        let first = "ab".startIndex
        let second = "ab".index(after: first)
        #expect(Scan.earlier((second, "b"), (first, "a"))?.phrase == "a")
        #expect(Scan.earlier((first, "a"), (second, "b"))?.phrase == "a")
        #expect(Scan.earlier(nil, (first, "a"))?.phrase == "a")
        #expect(Scan.earlier((first, "a"), nil)?.phrase == "a")
    }
}

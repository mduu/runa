import Foundation
import Platform
import Testing

@testable import FeatureWorktrees

/// A default branch that takes no direct changes, with the real git in temporary repositories.
@MainActor
struct ProtectedBranchTests {
    private func text(_ path: String, in root: URL) -> String? {
        try? String(contentsOf: root.appending(path: path), encoding: .utf8)
    }

    private func status(_ root: URL, _ git: GitRunner) async throws -> String {
        try await git.read(["status", "--porcelain", "--untracked-files=all"], in: root)
    }

    @Test func movesOpenChangesAndLeavesTheOthers() async throws {
        let fixture = try await WorktreeFixture()
        let (main, model) = (fixture.clone, fixture.model())
        try await fixture.commit("old\n", "gone.md", in: main)
        try await fixture.commit("code\n", "code.swift", in: main)
        try fixture.write("two\r\n", "a.md", in: main)
        try fixture.write("new\n", "Größe [1].md", in: main)
        try fixture.write("staged\n", "staged.md", in: main)
        try await fixture.git.write(["add", "staged.md"], in: main)
        try FileManager.default.removeItem(at: main.appending(path: "gone.md"))
        try fixture.write("changed\n", "code.swift", in: main)

        let files = ["a.md", "Größe [1].md", "staged.md", "gone.md"]
        let record = try #require(await model.moveChanges(files, for: "edit a", from: main, repository: main))
        #expect(model.errorMessage == nil && record.branch == "runa/edit-a")
        #expect(text("a.md", in: record.url) == "two\r\n" && text("Größe [1].md", in: record.url) == "new\n")
        #expect(text("staged.md", in: record.url) == "staged\n" && text("gone.md", in: record.url) == nil)
        #expect(text("a.md", in: main) == "one\n" && text("gone.md", in: main) == "old\n")
        // Only the file that the user did not move is still different.
        #expect(try await status(main, fixture.git) == " M code.swift\n")
    }

    @Test func movesRefusedCommitsAndKeepsOpenChanges() async throws {
        let fixture = try await WorktreeFixture()
        let (main, model) = (fixture.clone, fixture.model())
        try await fixture.commit("b\n", "b.md", in: main)
        let head = try await fixture.git.read(["rev-parse", "HEAD"], in: main)
        try fixture.write("open\n", "a.md", in: main)

        let record = try #require(await model.moveCommits(for: "Edit b.md", from: main, repository: main))
        #expect(model.errorMessage == nil)
        #expect(try await fixture.git.read(["rev-parse", "HEAD"], in: record.url) == head)
        #expect(
            try await fixture.git.read(["rev-parse", "HEAD"], in: main)
                == fixture.git.read(["rev-parse", "origin/main"], in: main))
        #expect(text("a.md", in: main) == "open\n" && text("b.md", in: main) == nil)
    }

    /// The file with open changes is also in the commits: git refuses, and nothing is lost.
    @Test func takesNoCommitsBackOverOpenChanges() async throws {
        let fixture = try await WorktreeFixture()
        let (main, model) = (fixture.clone, fixture.model())
        try await fixture.commit("two\n", "a.md", in: main)
        let head = try await fixture.git.read(["rev-parse", "HEAD"], in: main)
        try fixture.write("three\n", "a.md", in: main)
        _ = await model.moveCommits(for: "x", from: main, repository: main)
        #expect(model.errorMessage != nil && text("a.md", in: main) == "three\n")
        #expect(try await fixture.git.read(["rev-parse", "HEAD"], in: main) == head)
    }

    @Test func knowsWhatIsCommitted() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        #expect(await model.isCommitted("a.md", in: fixture.clone))
        try fixture.write("new\n", "new.md", in: fixture.clone)
        #expect(await !model.isCommitted("new.md", in: fixture.clone))
        try fixture.write("two\n", "a.md", in: fixture.clone)
        #expect(await !model.isCommitted("a.md", in: fixture.clone))
    }

    @Test func readsPullRequestsFromTheHistory() {
        func uses(_ requests: Int, _ others: Int, _ subject: String = "Add it (#12)") -> Bool {
            PullRequestHint.usesPullRequests(
                Array(repeating: subject, count: requests) + Array(repeating: "Fix it", count: others))
        }
        #expect(uses(30, 0) && uses(24, 6) && !uses(23, 7) && !uses(0, 30) && !uses(9, 0))
        for subject in ["Merge pull request #3 from a/b", "Merged PR 12: Add it", "Merge branch 'x' into 'main'"] {
            #expect(uses(10, 0, subject))
        }
        #expect(!uses(10, 0, "Fix (#12) again"))
    }
}

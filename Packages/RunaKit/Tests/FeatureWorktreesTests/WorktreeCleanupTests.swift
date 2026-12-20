import Foundation
import Platform
import RunaCore
import Testing

@testable import FeatureWorktrees

private let hour: TimeInterval = 3600
private let day = 24 * hour

/// Every row of the rules in specs/architecture.md §10.4.
struct CleanupPolicyTests {
    private func decide(
        unused: TimeInterval = 2 * day, isInUse: Bool = false, _ change: (inout WorktreeContents) -> Void = { _ in }
    ) -> CleanupPolicy.Decision {
        let now = Date.now
        let record = WorktreeRecord(
            path: "/t/a", repository: "/r", branch: "runa/a", startCommit: "start", created: .distantPast,
            lastUsed: now.addingTimeInterval(-unused), purpose: "a")
        var contents = WorktreeContents()
        contents.changedFiles = []
        contents.ignoredMarkdown = []
        contents.ownCommits = []
        contents.unpushedCommits = 0
        contents.branch = "runa/a"
        contents.head = "own"
        change(&contents)
        return CleanupPolicy.decide(record, contents: contents, isInUse: isInUse, now: now)
    }

    @Test func aMergedOrDeletedBranchGoes() {
        #expect(decide { $0.isMerged = true } == .finished)
        #expect(decide { $0.isUpstreamGone = true } == .finished)
    }

    @Test func anEmptyOneGoesAfterADay() {
        // A new branch is always an ancestor of the default branch. That alone does not make it merged.
        let empty: (inout WorktreeContents) -> Void = {
            $0.head = "start"
            $0.isMerged = true
            $0.unpushedCommits = 3
        }
        #expect(decide(unused: 2 * hour, empty) == .keep)
        #expect(decide(unused: 2 * day, empty) == .finished)
    }

    @Test func nothingInUseOrJustUsedGoes() {
        #expect(decide(isInUse: true) { $0.isMerged = true } == .keep)
        #expect(decide(unused: hour / 2) { $0.isMerged = true } == .keep)
    }

    @Test(
        arguments: [
            { $0.changedFiles = ["a.md"] }, { $0.changedFiles = nil }, { $0.ignoredMarkdown = ["CLAUDE.local.md"] },
            { $0.ignoredMarkdown = nil }, { $0.unpushedCommits = 1 }, { $0.unpushedCommits = nil },
            { $0.branch = nil }, { $0.branch = "other" }, { $0.isMerged = false },
        ] as [@Sendable (inout WorktreeContents) -> Void])
    func anythingThatCouldBeLostStaysAndIsOfferedAfterAWeek(change: @Sendable (inout WorktreeContents) -> Void) {
        let risky: (inout WorktreeContents) -> Void = {
            $0.isMerged = true
            change(&$0)
        }
        #expect(decide(unused: 2 * day, risky) == .keep)
        #expect(decide(unused: 8 * day, risky) == .offer)
    }
}

/// Runs the real git in temporary repositories.
@MainActor
struct WorktreesModelTests {
    private func make(_ purpose: String, _ model: WorktreesModel, _ fixture: WorktreeFixture) async throws
        -> WorktreeRecord
    {
        let record = await model.create(for: purpose, from: fixture.clone, repository: fixture.clone)
        return try #require(record, "\(model.errorMessage ?? "")")
    }

    private func finished(_ model: WorktreesModel, _ now: Date) async -> [String] {
        await model.findFinished(isRequested: true, now: now)
        return model.finished.map(\.branch)
    }

    @Test func createsOutsideTheRepositoryAndRemembers() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        try fixture.write("not committed\n", "a.md", in: fixture.clone)
        let first = try await make("Export spec", model, fixture)
        let second = try await make("Export spec", model, fixture)
        #expect(first.branch == "runa/export-spec" && second.branch == "runa/export-spec-2")
        #expect(first.path == fixture.support.path + "/worktrees/my repo/export-spec")
        #expect(try String(contentsOf: first.url.appending(path: "a.md"), encoding: .utf8) == "one\n")
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: fixture.clone.path).sorted() == [
                ".git", ".gitignore", "a.md",
            ])
        #expect(fixture.model().records.map(\.branch) == ["runa/export-spec-2", "runa/export-spec"])
        let listed = await GitWorktreeLister().worktrees(of: fixture.clone) ?? []
        #expect(Set(listed.dropFirst().map(\.url.path)) == [first.path, second.path])
    }

    @Test func cleansUpEmptyAndMergedWorktreesOnly() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        let empty = try await make("Empty", model, fixture)
        let merged = try await make("Merged", model, fixture)
        let unmerged = try await make("Unmerged", model, fixture)
        let changed = try await make("Changed", model, fixture)
        let ignored = try await make("Ignored", model, fixture)
        try await fixture.commit("m\n", "m.md", in: merged.url)
        try await fixture.commit("u\n", "u.md", in: unmerged.url)
        try fixture.write("c\n", "c.md", in: changed.url)
        try fixture.write("private\n", "CLAUDE.local.md", in: ignored.url)
        try await fixture.git.write(["merge", "-q", "--no-edit", merged.branch], in: fixture.clone)

        // Merged, but not pushed: the commits are on no remote.
        var now = Date.now.addingTimeInterval(2 * hour)
        #expect(await finished(model, now).isEmpty)
        try await fixture.git.write(["push", "-q"], in: fixture.clone)
        #expect(await finished(model, now) == [merged.branch])
        // Looking removes nothing.
        #expect(fixture.exists(merged))
        await model.removeFinished(model.finished, now: now)
        #expect(!fixture.exists(merged) && fixture.exists(empty) && model.finished.isEmpty)

        now = .now.addingTimeInterval(8 * day)
        #expect(await finished(model, now) == [empty.branch])
        await model.removeFinished(model.finished, now: now)
        #expect(model.errorMessage == nil && !fixture.exists(empty))
        #expect([unmerged, changed, ignored].allSatisfy(fixture.exists))
        #expect(model.offered == Set([unmerged, changed, ignored].map(\.path)))
        let branches = try await fixture.git.read(["branch", "--format=%(refname:short)"], in: fixture.clone)
        #expect(!branches.contains("empty") && !branches.contains("runa/merged"))
        #expect(branches.contains(unmerged.branch))
    }

    @Test func asksOnceAndLooksAgainBeforeItRemoves() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        let kept = try await make("Kept", model, fixture)
        let changed = try await make("Changed", model, fixture)
        let now = Date.now.addingTimeInterval(2 * day)
        #expect(await Set(finished(model, now)) == [kept.branch, changed.branch])
        model.keep(model.finished.filter { $0.path == kept.path })
        #expect(await finished(model, now) == [changed.branch])
        // Also after the next start, but not when the user looks for them.
        #expect(await finished(fixture.model(), now) == [changed.branch])
        await model.findFinished(isRequested: true, includesKept: true, now: now)
        #expect(model.finished.count == 2)

        // A file that came after the question.
        let agreed = model.finished
        try fixture.write("new\n", "new.md", in: changed.url)
        await model.removeFinished(agreed, now: now)
        #expect(!fixture.exists(kept) && fixture.exists(changed) && model.errorMessage != nil)

        // Opening a worktree takes back the question.
        try FileManager.default.removeItem(at: changed.url.appending(path: "new.md"))
        #expect(await finished(model, now) == [changed.branch])
        model.markUsed(changed.url, now: now)
        #expect(model.finished.isEmpty)
    }

    @Test func keepsAWorktreeThatAProcessOrTheUserIsIn() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        let record = try await make("Busy", model, fixture)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["60"]
        process.currentDirectoryURL = record.url
        try process.run()
        let now = Date.now.addingTimeInterval(2 * day)
        #expect(await finished(model, now).isEmpty)
        process.terminate()
        process.waitUntilExit()
        model.isInUse = { $0.path == record.path }
        #expect(await finished(model, now).isEmpty)
        try await fixture.git.write(["worktree", "lock", record.path], in: fixture.clone)
        model.isInUse = { _ in false }
        #expect(await finished(model, now).isEmpty)
        try await fixture.git.write(["worktree", "unlock", record.path], in: fixture.clone)
        #expect(await finished(model, now) == [record.branch])
    }

    @Test func neverTouchesAForeignWorktreeByItself() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        let folder = fixture.base.canonical.appending(path: "foreign", directoryHint: .isDirectory)
        try await fixture.git.write(["worktree", "add", "-q", "-b", "theirs", folder.path], in: fixture.clone)
        #expect(await finished(model, .now.addingTimeInterval(30 * day)).isEmpty)

        let listed = await GitWorktreeLister().worktrees(of: fixture.clone) ?? []
        let worktree = try #require(listed.first { $0.branch == "theirs" })
        try fixture.write("new\n", "new.md", in: folder)
        let refused = await model.prepareRemoval(of: worktree, repository: fixture.clone)
        #expect(refused.record == nil && refused.contents.changedFiles == ["new.md"])
        #expect(await !model.remove(refused))
        #expect(model.errorMessage != nil && FileManager.default.fileExists(atPath: folder.path))

        try FileManager.default.removeItem(at: folder.appending(path: "new.md"))
        #expect(await model.remove(await model.prepareRemoval(of: worktree, repository: fixture.clone)))
        #expect(!FileManager.default.fileExists(atPath: folder.path))
        let branches = try await fixture.git.read(["branch"], in: fixture.clone)
        #expect(branches.contains("theirs"))
    }

    @Test func aRemovalOnAClickTakesOnlyWhatTheSheetShowed() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        let record = try await make("Draft", model, fixture)
        try await fixture.commit("own\n", "own.md", in: record.url)
        try fixture.write("draft\n", "draft.md", in: record.url)
        let worktree = Worktree(url: record.url, branch: record.branch, head: "", isMain: false)
        let shown = await model.prepareRemoval(of: worktree, repository: fixture.clone)
        #expect(shown.contents.lostFiles == ["draft.md"])
        #expect(shown.contents.ownCommits?.count == 1)

        try fixture.write("later\n", "later.md", in: record.url)
        #expect(await !model.remove(shown))
        #expect(fixture.exists(record))
        #expect(await model.remove(await model.prepareRemoval(of: worktree, repository: fixture.clone)))
        #expect(!fixture.exists(record) && model.records.isEmpty)
        // The commit is not lost: git refused to delete the branch.
        #expect(try await fixture.git.read(["branch"], in: fixture.clone).contains(record.branch))
    }

    @Test func neverDeletesOutsideItsOwnFolder() async throws {
        let fixture = try await WorktreeFixture()
        let record = WorktreeRecord(
            path: fixture.support.path + "/worktrees/../../my repo", repository: fixture.clone.path, branch: "main",
            startCommit: "", created: .now, lastUsed: .now, purpose: "")
        await #expect(throws: WorktreeError.outsideRunasFolder) {
            try await fixture.model().service.remove(record, force: true)
        }
        #expect(FileManager.default.fileExists(atPath: fixture.clone.path))
    }
}

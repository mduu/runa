import Foundation
import Platform
import RunaCore
import Testing

@testable import FeatureWorktrees

/// Brings the changes of a worktree to the main working copy, with the real git in temporary repositories.
@MainActor
struct BringTests {
    @MainActor
    private struct Place {
        let fixture: WorktreeFixture
        let model: WorktreesModel
        let tree: URL
        var main: URL { fixture.clone }

        func text(_ path: String, in root: URL? = nil) -> String? {
            try? String(contentsOf: (root ?? main).appending(path: path), encoding: .utf8)
        }

        func plan() async throws -> BringPlan {
            let trees = await GitWorktreeLister().worktrees(of: main) ?? []
            let source = try #require(trees.first { $0.url.path == tree.path })
            return try #require(await model.prepareBring(from: source, to: trees[0]))
        }

        func status() async throws -> [String] {
            try await fixture.git.read(["status", "--porcelain", "--untracked-files=all"], in: main)
                .split(separator: "\n").map(String.init)
        }
    }

    private func place() async throws -> Place {
        let fixture = try await WorktreeFixture()
        try await fixture.commit("1\n2\n3\n4\n5\n6\n7\n8\n9\n", "b.md", in: fixture.clone)
        try await fixture.commit("old\n", "gone.md", in: fixture.clone)
        let model = fixture.model()
        let record = try #require(await model.create(for: "Work", from: fixture.clone, repository: fixture.clone))
        return Place(fixture: fixture, model: model, tree: record.url)
    }

    @Test func bringsCommitsAndOpenChangesWithoutACommit() async throws {
        let place = try await place()
        let (fixture, tree) = (place.fixture, place.tree)
        try await fixture.commit("one, committed\n", "a.md", in: tree)
        try fixture.write("1\r\n2\r\n", "b.md", in: tree)
        try FileManager.default.createDirectory(at: tree.appending(path: "new [x]"), withIntermediateDirectories: true)
        try fixture.write("new\n", "new [x]/Größe.md", in: tree)
        try FileManager.default.removeItem(at: tree.appending(path: "gone.md"))
        let latin = Data([0x67, 0x72, 0xFC, 0x6E, 0x0A])
        try latin.write(to: tree.appending(path: "latin.txt"))
        try await fixture.git.write(["add", "latin.txt"], in: tree)
        let head = try await fixture.git.read(["rev-parse", "HEAD"], in: place.main)

        let plan = try await place.plan()
        #expect(plan.problem == nil && plan.commits == 1)
        #expect(Set(plan.files) == ["a.md", "b.md", "gone.md", "latin.txt", "new [x]/Größe.md"])
        #expect(await place.model.bring(plan))

        #expect(place.text("a.md") == "one, committed\n" && place.text("b.md") == "1\r\n2\r\n")
        #expect(place.text("new [x]/Größe.md") == "new\n" && place.text("gone.md") == nil)
        #expect(try Data(contentsOf: place.main.appending(path: "latin.txt")) == latin)
        #expect(try await fixture.git.read(["rev-parse", "HEAD"], in: place.main) == head)
        #expect(try await fixture.git.read(["diff", "--cached", "--name-only"], in: place.main).isEmpty)
        // The worktree did not change, and a second time there is nothing to do.
        #expect(place.text("a.md", in: tree) == "one, committed\n")
        let again = try await place.plan()
        #expect(again.problem == .nothingToBring && again.alreadyThere.count == 5)
    }

    @Test func keepsWhatChangedInMainMeanwhile() async throws {
        let place = try await place()
        try place.fixture.write("1\n2\n3\n4\n5\n6\n7\n8\nnine\n", "b.md", in: place.tree)
        try await place.fixture.commit("one!\n2\n3\n4\n5\n6\n7\n8\n9\n", "b.md", in: place.main)
        try place.fixture.write("mine\n", "a.md", in: place.main)
        #expect(await place.model.bring(try await place.plan()))
        #expect(place.text("b.md") == "one!\n2\n3\n4\n5\n6\n7\n8\nnine\n" && place.text("a.md") == "mine\n")
    }

    @Test func doesNothingWhenSomethingIsInTheWay() async throws {
        let place = try await place()
        let fixture = place.fixture
        try fixture.write("theirs\n", "a.md", in: place.tree)
        try fixture.write("new\n", "new.md", in: place.tree)
        try fixture.write("ignored\n", "x.local.md", in: place.tree)

        // Not committed there, and a file with the same name.
        try fixture.write("mine\n", "a.md", in: place.main)
        try fixture.write("other\n", "new.md", in: place.main)
        let changed = try await place.plan()
        #expect(changed.problem == .changedThere(["a.md", "new.md"]) && !changed.files.contains("x.local.md"))
        #expect(await !place.model.bring(changed))

        // Committed there, in the same line.
        try FileManager.default.removeItem(at: place.main.appending(path: "new.md"))
        try await fixture.commit("mine\n", "a.md", in: place.main)
        let conflict = try await place.plan()
        #expect(conflict.problem == .conflict)
        #expect(await !place.model.bring(conflict))
        #expect(place.text("a.md") == "mine\n" && place.text("new.md") == nil)
        #expect(try await place.status().isEmpty)
    }

    @Test func bringsOnlyWhatTheSheetShowed() async throws {
        let place = try await place()
        try place.fixture.write("new\n", "new.md", in: place.tree)
        let plan = try await place.plan()
        try place.fixture.write("later\n", "later.md", in: place.tree)
        #expect(await !place.model.bring(plan))
        #expect(try await place.status().isEmpty && place.model.errorMessage != nil)
    }

    /// One file cannot be written. The others must look as before, also the merged one.
    @Test func putsAllBackWhenOneFileFails() async throws {
        let place = try await place()
        let fixture = place.fixture
        try fixture.write("1\n2\n3\n4\n5\n6\n7\n8\nnine\n", "b.md", in: place.tree)
        try await fixture.commit("one!\n2\n3\n4\n5\n6\n7\n8\n9\n", "b.md", in: place.main)
        try fixture.write("new\n", "a.md", in: place.tree)
        try FileManager.default.removeItem(at: place.tree.appending(path: "gone.md"))
        let locked = place.main.appending(path: "zz", directoryHint: .isDirectory)
        for root in [place.tree, place.main] {
            try FileManager.default.createDirectory(at: root.appending(path: "zz"), withIntermediateDirectories: true)
        }
        try fixture.write("z\n", "zz/z.md", in: place.tree)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        let plan = try await place.plan()
        #expect(plan.problem == nil && plan.mergedFiles == ["b.md"] && plan.files.count == 4)
        #expect(await !place.model.bring(plan))
        #expect(place.text("a.md") == "one\n" && place.text("gone.md") == "old\n")
        #expect(place.text("b.md")?.hasPrefix("one!") == true && place.text("b.md")?.hasSuffix("9\n") == true)
        #expect(try await place.status().isEmpty)
    }

    /// The user's own settings must not change the files.
    @Test func doesNotDependOnTheSettingsOfGit() async throws {
        let place = try await place()
        for (key, value) in [
            ("diff.noprefix", "true"), ("diff.external", "/usr/bin/false"), ("color.ui", "always"),
            ("core.quotePath", "true"), ("apply.whitespace", "error"), ("diff.renames", "copies"),
            ("core.autocrlf", "input"),
        ] { try await place.fixture.git.write(["config", key, value], in: place.main) }
        try place.fixture.write("one  \r\n", "a.md", in: place.tree)
        try place.fixture.write("1\n2\n3\n4\n5\n6\n7\n8\n9  \n", "b.md", in: place.tree)
        try await place.fixture.commit("one!\n2\n3\n4\n5\n6\n7\n8\n9\n", "b.md", in: place.main)
        #expect(await place.model.bring(try await place.plan()))
        #expect(place.text("a.md") == "one  \r\n" && place.text("b.md") == "one!\n2\n3\n4\n5\n6\n7\n8\n9  \n")
    }
}

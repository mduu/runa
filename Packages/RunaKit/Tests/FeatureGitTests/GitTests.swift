import Foundation
import Platform
import RunaCore
import Testing

@testable import FeatureGit

struct StatusParserTests {
    @Test func readsBranchAndEveryKindOfChange() {
        let output = [
            "# branch.oid 1234", "# branch.head feature/x", "# branch.upstream origin/feature/x", "# branch.ab +2 -3",
            "1 .M N... 100644 100644 100644 a b specs/my file.md",
            "1 A. N... 000000 100644 100644 a b new.md",
            "1 .D N... 100644 100644 000000 a b gone.md",
            "2 R. N... 100644 100644 100644 a b R100 new name.md", "old name.md",
            "u UU N... 100644 100644 100644 100644 a b c both.md",
            "? un tracked.md",
        ].joined(separator: "\0")
        let status = StatusParser.parse(output)
        #expect(status.branch == "feature/x")
        #expect(status.upstream == "origin/feature/x")
        #expect(status.ahead == 2)
        #expect(status.behind == 3)
        #expect(
            status.changes == [
                GitFileChange(path: "specs/my file.md", state: .modified),
                GitFileChange(path: "new.md", state: .added),
                GitFileChange(path: "gone.md", state: .deleted),
                GitFileChange(path: "new name.md", state: .renamed, originalPath: "old name.md"),
                GitFileChange(path: "both.md", state: .conflicted),
                GitFileChange(path: "un tracked.md", state: .untracked),
            ])
    }

    @Test func aCopyDoesNotBringTheOldFile() {
        let output = "2 C. N... 100644 100644 100644 a b C100 copy.md\0source.md\0"
        #expect(StatusParser.parse(output).changes == [GitFileChange(path: "copy.md", state: .added)])
    }

    @Test func detachedHeadHasNoBranch() {
        #expect(StatusParser.parse("# branch.head (detached)\0").branch == nil)
    }
}

struct CommitSelectionTests {
    @Test func ticksOnlyMarkdownAndNeedsAMessage() {
        var selection = CommitSelection(changes: [
            GitFileChange(path: "a.md", state: .modified), GitFileChange(path: "b.swift", state: .modified),
            GitFileChange(path: "c.md", state: .conflicted),
        ])
        #expect(selection.chosen.map(\.path) == ["a.md"])
        #expect(!selection.canCommit(message: "  \n"))
        #expect(selection.canCommit(message: "Fix"))
        selection.ticked = []
        #expect(!selection.canCommit(message: "Fix"))
    }
}

/// Runs the real git in temporary repositories: never the network, never a repository of the user.
struct GitServiceTests {
    private let git = GitRunner()
    private let service = GitService()

    private func repository() async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "runa-git-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try await git.write(["init", "-q", "-b", "main"], in: url)
        try await configure(url)
        return url.canonical
    }

    private func configure(_ url: URL) async throws {
        for (key, value) in [
            ("user.name", "Test"), ("user.email", "test@example.com"), ("commit.gpgsign", "false"),
            ("core.hooksPath", "/dev/null"),
        ] {
            try await git.write(["config", key, value], in: url)
        }
    }

    private func write(_ text: String, _ path: String, in root: URL) throws {
        try Data(text.utf8).write(to: root.appending(path: path))
    }

    private func commitAll(_ message: String, in root: URL) async throws {
        try await git.write(["add", "."], in: root)
        try await git.write(["commit", "-q", "-m", message], in: root)
    }

    @Test func commitsExactlyTheChosenFiles() async throws {
        let root = try await repository()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("one\n", "a.md", in: root)
        try write("code\n", "b.swift", in: root)
        try await commitAll("Start", in: root)

        try write("two\n", "a.md", in: root)
        try write("new\n", "new [1].md", in: root)
        try write("other\n", "new 1.md", in: root)
        try write("changed\n", "b.swift", in: root)
        try write("staged\n", "staged.txt", in: root)
        try await git.write(["add", "staged.txt"], in: root)

        let changes = try await service.status(of: root).changes
        let chosen = changes.filter { ["a.md", "new [1].md"].contains($0.path) }
        #expect(chosen.count == 2)
        try await service.commit(chosen, message: "Edit specs", in: root)

        let files = try await git.read(["show", "--name-only", "--format=%B", "-z", "HEAD"], in: root)
        #expect(files.contains("a.md") && files.contains("new [1].md"))
        #expect(!files.contains("b.swift") && !files.contains("staged.txt") && !files.contains("new 1.md"))
        #expect(!files.contains("Co-Authored-By"))
        let left = try await service.status(of: root).changes
        #expect(Set(left.map(\.path)) == ["b.swift", "staged.txt", "new 1.md"])
        #expect(left.first { $0.path == "staged.txt" }?.state == .added)
    }

    @Test func aRejectedCommitLeavesNothingStaged() async throws {
        let root = try await repository()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("one\n", "a.md", in: root)
        try await commitAll("Start", in: root)
        let hooks = root.appending(path: ".git/test-hooks")
        try FileManager.default.createDirectory(at: hooks, withIntermediateDirectories: true)
        try write("#!/bin/sh\necho refused >&2\nexit 1\n", ".git/test-hooks/pre-commit", in: root)
        let hook = hooks.appending(path: "pre-commit").path
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook)
        try await git.write(["config", "core.hooksPath", hooks.path], in: root)
        try write("new\n", "new.md", in: root)
        let changes = try await service.status(of: root).changes
        await #expect(throws: GitError.self) { try await service.commit(changes, message: "x", in: root) }
        #expect(try await git.read(["diff", "--cached", "--name-only", "--ita-invisible-in-index"], in: root).isEmpty)
        try await git.write(["config", "core.hooksPath", "/dev/null"], in: root)
        try await service.commit(try await service.status(of: root).changes, message: "y", in: root)
        #expect(try await git.read(["show", "HEAD:new.md"], in: root) == "new\n")
    }

    @Test func pullRebasesPushesAndStopsOnAConflict() async throws {
        let origin = try await repository()
        defer { try? FileManager.default.removeItem(at: origin) }
        try await git.write(["config", "receive.denyCurrentBranch", "updateInstead"], in: origin)
        try write("one\n", "a.md", in: origin)
        try await commitAll("Start", in: origin)
        let clone = origin.deletingLastPathComponent().appending(path: origin.lastPathComponent + "-clone")
        defer { try? FileManager.default.removeItem(at: clone) }
        try await git.write(["clone", "-q", origin.path, clone.path], in: origin)
        try await configure(clone)

        try write("theirs\n", "b.md", in: origin)
        try await commitAll("Theirs", in: origin)
        try write("mine\n", "c.md", in: clone)
        try await commitAll("Mine", in: clone)
        try await service.pull(autostash: false, in: clone)
        var status = try await service.status(of: clone)
        #expect(status.ahead == 1 && status.behind == 0)
        try await service.push(status, in: clone)
        #expect(try await service.status(of: clone).ahead == 0)

        try write("origin\n", "a.md", in: origin)
        try await commitAll("Conflict 1", in: origin)
        try write("clone\n", "a.md", in: clone)
        try await commitAll("Conflict 2", in: clone)
        await #expect(throws: GitError.self) { try await service.pull(autostash: false, in: clone) }
        status = try await service.status(of: clone)
        #expect(status.operation == .rebase)
        #expect(status.changes.contains { $0.state == .conflicted })
        try await service.abortRebase(in: clone)
        #expect(try await service.status(of: clone).operation == nil)
    }
}

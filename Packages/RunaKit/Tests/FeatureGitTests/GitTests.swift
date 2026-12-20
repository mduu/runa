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

struct ChangeStateTests {
    @Test func namesTheFirstOpenStep() {
        func headline(files: Int = 0, upstream: String? = "origin/x", ahead: Int = 0, behind: Int = 0)
            -> ChangeState.Headline
        {
            var status = RepositoryStatus()
            status.changes = (0..<files).map { GitFileChange(path: "\($0).md", state: .modified) }
            (status.upstream, status.ahead, status.behind) = (upstream, ahead, behind)
            return ChangeState(status).headline
        }
        #expect(headline() == .upToDate && headline(behind: 2) == .newOnServer(2))
        #expect(headline(files: 3, ahead: 1) == .notCommitted(3) && headline(ahead: 1, behind: 1) == .notPushed(1))
        #expect(headline(upstream: nil) == .notPublished && headline(files: 1, upstream: nil) == .notCommitted(1))
    }
}

struct RemotePageTests {
    @Test func opensAPullRequest() throws {
        let page = try #require(URL(string: "https://github.com/a/b"))
        #expect(
            RemotePage.pullRequest(on: page, from: "runa/edit-a", to: "main")?.absoluteString
                == "https://github.com/a/b/compare/main...runa/edit-a?expand=1")
        let other = try #require(URL(string: "https://git.example.com/a/b"))
        #expect(RemotePage.pullRequest(on: other, from: "x", to: "main") == nil)
    }

    @Test(arguments: [
        ("remote: error: GH006: Protected branch update failed for refs/heads/main.", true),
        ("remote: - Changes must be made through a pull request.", true),
        ("! [remote rejected] main -> main (TF402455: Pushes to this branch are not permitted)", true),
        ("remote: GitLab: You are not allowed to push code to protected branches on this project.", true),
        ("remote: error: GH013: Repository rule violations found\n- Push cannot contain secrets", false),
        ("! [rejected] main -> main (non-fast-forward)", false), ("Permission denied (publickey).", false),
    ])
    func knowsAProtectedBranch(message: String, isProtected: Bool) {
        #expect(PushRefusal.isProtectedBranch(message) == isProtected)
    }

    @Test(
        arguments: [
            ("git@github.com:mduu/runa.git", "https://github.com/mduu/runa"),
            ("https://github.com/mduu/runa.git\n", "https://github.com/mduu/runa"),
            ("https://user:secret@github.com/mduu/runa", "https://github.com/mduu/runa"),
            ("ssh://git@git.example.com:2222/team/sub/app.git", "https://git.example.com/team/sub/app"),
            ("/Users/x/repo.git", nil), ("file:///x/repo", nil), ("work:team/app.git", nil), ("../repo", nil),
            ("", nil),
        ] as [(String, String?)])
    func findsThePageWithoutCredentials(remote: String, page: String?) {
        #expect(RemotePage.url(for: remote)?.absoluteString == page)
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

    @Test func readsTheHistoryOfAFileAlsoFromBeforeARename() async throws {
        let root = try await repository()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("one\r\ntwo\r\n", "old [1].md", in: root)
        try await commitAll("Start | with, signs", in: root)
        try write("x\n", "other.md", in: root)
        try await commitAll("Other file", in: root)
        try await git.write(["mv", "old [1].md", "new.md"], in: root)
        try await commitAll("Rename", in: root)
        try write("one\r\n2\r\nthree\r\n", "new.md", in: root)
        try await commitAll("Change", in: root)

        let history = try await service.history(of: "new.md", in: root)
        #expect(history.map(\.subject) == ["Change", "Rename", "Start | with, signs"])
        #expect(history.map(\.added) == [2, 0, 2] && history.map(\.removed) == [1, 0, 0])
        #expect(history.map(\.oldPath) == [nil, "old [1].md", nil])
        #expect(history.map(\.path) == ["new.md", "new.md", "old [1].md"] && history[0].author == "Test")
        #expect(await service.text(of: "new.md", at: history[0].hash, in: root) == "one\n2\nthree\n")
        #expect(await service.text(of: "old [1].md", at: history[2].hash + "^", in: root).isEmpty)
    }

    @MainActor
    @Test func theHistoryKnowsWhatIsPushed() async throws {
        let root = try await repository()
        let server = FileManager.default.temporaryDirectory
            .appending(path: "runa-server-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: server, withIntermediateDirectories: true)
        defer { for folder in [root, server] { try? FileManager.default.removeItem(at: folder) } }
        try await git.write(["init", "-q", "--bare"], in: server)
        try write("1\n", "a.md", in: root)
        try await commitAll("First", in: root)
        let model = HistoryModel()
        model.open(DocumentID(root: root, path: "a.md"), isInRepository: true)
        await model.refresh()
        // Without a server, nothing can be pushed.
        #expect(model.commits.count == 1 && model.marks.unpushed == nil)

        try await git.write(["remote", "add", "origin", server.path], in: root)
        await model.refresh()
        #expect(model.marks.unpushed == [model.commits[0].hash])
        try await git.write(["push", "-q", "-u", "origin", "HEAD"], in: root)
        try write("2\n", "a.md", in: root)
        try await commitAll("Second", in: root)
        await model.refresh()
        #expect(model.commits.map(\.subject) == ["Second", "First"] && model.marks.unpushed == [model.commits[0].hash])
        let hashes = model.commits.map(\.hash)
        let name = try #require(await git.defaultBranch(in: root))
        #expect(
            model.marks.main == [
                .init(name: name, place: .mac, hash: hashes[0]), .init(name: name, place: .server, hash: hashes[1]),
            ])
        try await git.write(["push", "-q"], in: root)
        await model.refresh()
        #expect(model.marks.unpushed == [] && model.marks.newerInMain == 0)
        #expect(model.marks.main == [.init(name: name, place: .both, hash: hashes[0])])

        // A branch from the first commit, with a commit of its own.
        try await git.write(["switch", "-q", "-c", "work", hashes[1]], in: root)
        try write("work\n", "a.md", in: root)
        try await commitAll("Work", in: root)
        await model.refresh()
        #expect(model.marks.main == [.init(name: name, place: .both, hash: hashes[1])])
        #expect(model.marks.newerInMain == 1 && model.marks.unpushed == [model.commits[0].hash])
    }

    @MainActor
    @Test func showsTheVersionsOfACommitAndOfNow() async throws {
        let root = try await repository()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appending(path: "docs"), withIntermediateDirectories: true)
        try write("1\n", "docs/a.md", in: root)
        let document = DocumentID(root: root, path: "docs/a.md")
        let model = HistoryModel()
        model.open(document, isInRepository: true)
        // Before the first commit, everything is new.
        await model.show(.current)
        #expect(model.versions == .init(before: "", after: nil))

        try await commitAll("First", in: root)
        try write("2\n", "docs/a.md", in: root)
        try await commitAll("Second", in: root)
        await model.refresh()
        #expect(model.commits.map(\.subject) == ["Second", "First"] && model.versions?.before == "2\n")
        await model.show(.commit(model.commits[0]))
        #expect(model.versions == .init(before: "1\n", after: "2\n"))

        // The window asks for both at the same time.
        await model.show(nil)
        async let list: Void = model.refresh()
        async let changes: Void = model.show(.current)
        _ = await (list, changes)
        #expect(model.commits.count == 2 && model.versions == .init(before: "2\n", after: nil))
        await model.show(.commit(model.commits[0]))

        // A file in a folder of the repository, as in the window of a single file.
        model.open(DocumentID(root: root.appending(path: "docs"), path: "a.md"), isInRepository: true)
        #expect(model.selection == nil && model.commits.isEmpty)
        await model.refresh()
        await model.show(.current)
        #expect(model.commits.count == 2 && model.versions?.before == "2\n")
        await model.show(.commit(model.commits[1]))
        #expect(model.versions == .init(before: "", after: "1\n"))

        model.open(DocumentID(root: URL(fileURLWithPath: "/tmp"), path: "x.md"), isInRepository: false)
        #expect(!model.isAvailable && model.selection == nil)
    }

    @MainActor
    @Test func aPushSaysWhatItLeavesBehind() async throws {
        let origin = try await repository()
        defer { try? FileManager.default.removeItem(at: origin) }
        try await git.write(["config", "receive.denyCurrentBranch", "ignore"], in: origin)
        try write("one\n", "a.md", in: origin)
        try await commitAll("Start", in: origin)
        let clone = origin.deletingLastPathComponent().appending(
            path: origin.lastPathComponent + "-clone", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: clone) }
        try await git.write(["clone", "-q", origin.path, clone.path], in: origin)
        try await configure(clone)
        func branches() async throws -> String { try await git.read(["branch", "--list", "new"], in: origin) }

        // A new branch with a change that is not committed: the push would publish an empty branch.
        try await git.write(["switch", "-q", "-c", "new"], in: clone)
        try write("two\n", "a.md", in: clone)
        let model = GitModel()
        await model.push(clone)
        #expect(model.pushNeedsDecision == .init(root: clone, files: ["a.md"], isEmptyBranch: true))
        #expect(try await branches().isEmpty)

        // Code that is not committed is the user's own business, once there is a commit to push.
        try await commitAll("Two", in: clone)
        try write("x\n", "b.swift", in: clone)
        model.pushNeedsDecision = nil
        await model.push(clone)
        #expect(model.pushNeedsDecision == nil && model.errorMessage == nil)
        #expect(try await !branches().isEmpty)
        #expect(model.running == nil && model.justDone == .push)

        try write("three\n", "a.md", in: clone)
        await model.push(clone)
        #expect(model.pushNeedsDecision == .init(root: clone, files: ["a.md"], isEmptyBranch: false))
        model.pushNeedsDecision = nil
        await model.push(clone, isDecided: true)
        #expect(model.pushNeedsDecision == nil)
    }

    @MainActor
    @Test func aFetchShowsNewCommitsAndChangesNoFile() async throws {
        let origin = try await repository()
        defer { try? FileManager.default.removeItem(at: origin) }
        try write("one\n", "a.md", in: origin)
        try await commitAll("Start", in: origin)
        let clone = origin.deletingLastPathComponent().appending(
            path: origin.lastPathComponent + "-clone", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: clone) }
        try await git.write(["clone", "-q", origin.path, clone.path], in: origin)
        let model = GitModel()
        #expect(await model.lastFetch(of: clone) == nil)
        try write("two\n", "a.md", in: origin)
        try await commitAll("Two", in: origin)
        try write("mine\n", "a.md", in: clone)

        await model.fetch(clone)
        #expect(model.errorMessage == nil && model.justDone == .fetch)
        #expect(try await service.status(of: clone).behind == 1)
        #expect(try String(contentsOf: clone.appending(path: "a.md"), encoding: .utf8) == "mine\n")
        #expect(await model.lastFetch(of: clone) != nil)

        // One that fails does not stop the other one.
        try write("three\n", "a.md", in: origin)
        try await commitAll("Three", in: origin)
        let gone = origin.appending(path: "gone", directoryHint: .isDirectory)
        await model.fetchAll([gone, clone])
        #expect(try await service.status(of: clone).behind == 2)
        #expect(model.errorMessage?.hasPrefix("gone: ") == true && model.running == nil)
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

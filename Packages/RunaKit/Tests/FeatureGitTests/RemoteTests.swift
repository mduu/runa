import Foundation
import Platform
import RunaCore
import Testing

@testable import FeatureGit

extension GitServiceTests {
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
        #expect(await model.lastLook(of: clone) == .never)
        try write("two\n", "a.md", in: origin)
        try await commitAll("Two", in: origin)
        try write("mine\n", "a.md", in: clone)

        await model.fetch(clone)
        #expect(model.errorMessage == nil && model.justDone == .fetch)
        #expect(try await service.status(of: clone).behind == 1)
        #expect(try String(contentsOf: clone.appending(path: "a.md"), encoding: .utf8) == "mine\n")
        guard case .worked = await model.lastLook(of: clone) else { throw GitError.failed(message: "no look") }

        // One that fails does not stop the other one.
        try write("three\n", "a.md", in: origin)
        try await commitAll("Three", in: origin)
        let gone = origin.appending(path: "gone", directoryHint: .isDirectory)
        await model.fetchAll([gone, clone])
        #expect(try await service.status(of: clone).behind == 2)
        #expect(model.errorMessage?.hasPrefix("gone: ") == true && model.running == nil)

        // Without a click: no error, also when the server is gone.
        model.errorMessage = nil
        try write("four\n", "a.md", in: origin)
        try await commitAll("Four", in: origin)
        await model.fetchQuietly([gone, clone])
        #expect(try await service.status(of: clone).behind == 3 && model.errorMessage == nil)
        try FileManager.default.removeItem(at: origin)
        await model.fetchQuietly([clone])
        #expect(model.errorMessage == nil && model.running == nil)
        guard case .failed = await model.lastLook(of: clone) else { throw GitError.failed(message: "no failure") }
    }

    /// Without `--prune`, git never marks a branch that the server deleted as gone, and the cleanup finds nothing.
    @Test func aFetchForgetsTheBranchesThatTheServerDeleted() async throws {
        let origin = try await repository()
        defer { try? FileManager.default.removeItem(at: origin) }
        try write("one\n", "a.md", in: origin)
        try await commitAll("Start", in: origin)
        try await git.write(["branch", "feature"], in: origin)
        let clone = origin.deletingLastPathComponent().appending(
            path: origin.lastPathComponent + "-pruned", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: clone) }
        try await git.write(["clone", "-q", origin.path, clone.path], in: origin)
        try await git.write(["branch", "-q", "--track", "feature", "origin/feature"], in: clone)
        try await git.write(["branch", "-q", "-D", "feature"], in: origin)

        try await service.fetch(in: clone)
        let track = try await git.read(["for-each-ref", "--format=%(upstream:track)", "refs/heads/feature"], in: clone)
        #expect(track.contains("[gone]"))
        // A commit on it after the merge is not pushed: Runa offers to publish the branch again.
        try await git.write(["switch", "-q", "feature"], in: clone)
        try write("more\n", "a.md", in: clone)
        try await commitAll("More", in: clone)
        #expect(try await service.status(of: clone).upstream == nil)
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

struct ServerLookTests {
    @Test func theNewestFileCounts() {
        let (old, new) = (Date(timeIntervalSince1970: 1), Date(timeIntervalSince1970: 2))
        #expect(ServerLook.newest([]) == .never && ServerLook.newest([(old, 0), (new, 9)]) == .worked(new))
        #expect(ServerLook.newest([(old, 9), (new, 0)]) == .failed(new))
    }

    @Test func runaAsksAtMostEveryFifteenMinutes() {
        let now = Date.now
        #expect(AutoFetch.delay(last: nil, now: now) == 0)
        #expect(AutoFetch.delay(last: now.addingTimeInterval(-1000), now: now) == 0)
        #expect(AutoFetch.delay(last: now.addingTimeInterval(-600), now: now) == 300)
        #expect(AutoFetch.delay(last: now.addingTimeInterval(9999), now: now) == 900)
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

import Foundation
import Platform
import RunaCore

/// Status, commit, pull with rebase and push (specs/architecture.md §9). Nothing else.
public struct GitService: RepositoryStatusProviding {
    let git: GitRunner

    public init(git: GitRunner = GitRunner()) {
        self.git = git
    }

    public func status(of root: URL) async throws -> RepositoryStatus {
        async let output = git.read(
            ["status", "--porcelain=v2", "--branch", "--untracked-files=all", "-z"], in: root)
        async let operation = operation(in: root)
        var status = StatusParser.parse(try await output)
        status.operation = await operation
        return status
    }

    private func operation(in root: URL) async -> RepositoryStatus.Operation? {
        let names = ["rebase-merge", "rebase-apply", "MERGE_HEAD"]
        guard
            let output = try? await git.read(
                ["rev-parse"] + names.flatMap { ["--git-path", $0] }, in: root)
        else { return nil }
        let found = output.split(separator: "\n").map(String.init).filter {
            // Absolute in a linked worktree, relative to the working copy in the main one.
            FileManager.default.fileExists(atPath: $0.hasPrefix("/") ? $0 : root.appending(path: $0).path)
        }
        if found.contains(where: { $0.contains("rebase-") }) { return .rebase }
        return found.isEmpty ? nil : .merge
    }

    /// The change as a unified diff. A new file shows as added.
    public func diff(of change: GitFileChange, in root: URL) async throws -> String {
        if change.state == .untracked {
            let url = root.appending(path: change.path)
            let data = try await Task.detached { try Data(contentsOf: url) }.value
            guard let text = String(data: data, encoding: .utf8) else {
                return String(localized: "Binary file")
            }
            return text.split(separator: "\n", omittingEmptySubsequences: false).map { "+" + $0 }
                .joined(separator: "\n")
        }
        let paths = [change.originalPath, change.path].compactMap(\.self)
        let output = try await git.read(["--literal-pathspecs", "diff", "HEAD", "--"] + paths, in: root)
        // The header repeats the file name. Without a hunk (a pure rename) it is all there is.
        guard let hunk = output.range(of: "\n@@ ") else { return output }
        return String(output[output.index(after: hunk.lowerBound)...])
    }

    /// Commits exactly these files. Everything else stays as it is, also what is staged.
    public func commit(_ changes: [GitFileChange], message: String, in root: URL) async throws {
        guard !changes.isEmpty else { return }
        let new = changes.filter { $0.state == .untracked }.map(\.path)
        // Only the intent to add: if a hook stops the commit, no content stays staged.
        if !new.isEmpty {
            try await git.write(["--literal-pathspecs", "add", "--intent-to-add", "--"] + new, in: root)
        }
        let paths = changes.flatMap { [$0.originalPath, $0.path].compactMap(\.self) }
        try await git.write(["--literal-pathspecs", "commit", "-m", message, "--"] + paths, in: root)
    }

    public func pull(autostash: Bool, in root: URL) async throws {
        try await git.write(["pull", "--rebase"] + (autostash ? ["--autostash"] : ["--no-autostash"]), in: root)
    }

    /// Reads the state of the server. Branches and files of the user stay as they are. `--prune` drops the copies of
    /// branches that the server deleted, so that git can mark a branch whose upstream is gone.
    /// - Parameter isQuiet: nobody asked for it, so nothing may ask the user for a password.
    public func fetch(in root: URL, isQuiet: Bool = false) async throws {
        guard try await !git.read(["remote"], in: root).isEmpty else { return }
        try await git.write(
            ["fetch", "--quiet", "--prune"] + (isQuiet ? ["--no-auto-maintenance"] : []), in: root,
            environment: isQuiet ? ["SSH_ASKPASS_REQUIRE": "never", "GCM_INTERACTIVE": "never"] : [:])
    }

    /// git writes `FETCH_HEAD` with each fetch and pull, in the folder of the worktree.
    func lastLook(in root: URL) async -> ServerLook {
        guard
            let output = try? await git.read(
                ["rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir"], in: root)
        else { return .never }
        return .newest(
            Set(output.split(separator: "\n")).compactMap { folder in
                let path = String(folder) + "/FETCH_HEAD"
                guard let facts = try? FileManager.default.attributesOfItem(atPath: path),
                    let date = facts[.modificationDate] as? Date, let size = facts[.size] as? Int
                else { return nil }
                return (date, size)
            })
    }

    /// What a push would leave behind without a word. `nil`: nothing that Runa knows.
    func pushDecision(in root: URL) async -> GitModel.PushDecision? {
        guard let status = try? await status(of: root), !status.changes.isEmpty else { return nil }
        let files = status.markdownChanges.map(\.path)
        // A branch that is not published, and all its commits are on the remote already.
        let own = try? await git.read(["rev-list", "--count", "HEAD", "--not", "--remotes"], in: root)
        let isEmptyBranch = status.upstream == nil && own?.trimmingCharacters(in: .whitespacesAndNewlines) == "0"
        // Other files, for example code, are the user's own business.
        guard !files.isEmpty || isEmptyBranch else { return nil }
        return .init(root: root, files: files, isEmptyBranch: isEmptyBranch)
    }

    /// Pushes the branch. The first push of a branch sets its upstream. Never forced.
    public func push(_ status: RepositoryStatus, in root: URL) async throws {
        if status.upstream == nil, let branch = status.branch {
            try await git.write(["push", "-u", "origin", "--", branch], in: root)
        } else {
            try await git.write(["push"], in: root)
        }
    }

    public func abortRebase(in root: URL) async throws {
        try await git.write(["rebase", "--abort"], in: root)
    }
}

import Foundation
import Platform
import RunaCore

/// For a default branch that takes no direct changes (specs/architecture.md §10.6).
extension WorktreeService {
    /// True if nearly all of the last commits on the default branch came through pull requests.
    public func usesPullRequests(in root: URL) async -> Bool {
        guard let name = await defaultBranch(in: root) else { return false }
        for ref in ["refs/remotes/origin/" + name, "refs/heads/" + name] {
            if let log = try? await git.read(["log", "--first-parent", "-n", "30", "--format=%s", ref, "--"], in: root)
            {
                return PullRequestHint.usesPullRequests(log.split(separator: "\n").map(String.init))
            }
        }
        return false
    }

    func lastSubject(in root: URL) async -> String? {
        try? await git.read(["log", "-1", "--format=%s"], in: root)
    }

    /// The file is in the last commit and did not change since then.
    func isCommitted(_ path: String, in root: URL) async -> Bool {
        do {
            try await git.read(["cat-file", "-e", "HEAD:./" + path], in: root)
            try await git.read(
                ["--literal-pathspecs", "diff", "--quiet", "--no-ext-diff", "HEAD", "--", path], in: root)
            return true
        } catch {
            return false
        }
    }

    /// Moves uncommitted files from the main working copy to a new worktree that stands on the same commit. In the
    /// main working copy they go back to that commit, and new files go away. Nothing goes before its copy is proven.
    func moveChanges(_ paths: [String], from root: URL, to tree: URL) async throws {
        try Self.copy(paths, from: root, to: tree)
        guard paths.allSatisfy({ Self.isSame($0, root, tree) }) else { throw WorktreeError.changedMeanwhile }
        var committed: [String] = []
        for path in paths where (try? await git.read(["cat-file", "-e", "HEAD:./" + path], in: root)) != nil {
            committed.append(path)
        }
        let new = Set(paths).subtracting(committed)
        if !new.isEmpty {
            // Takes a staged new file out of the index. It stays on disk until the next step.
            _ = try? await git.write(
                ["--literal-pathspecs", "rm", "--cached", "--quiet", "--ignore-unmatch", "--force", "--"]
                    + new.sorted(),
                in: root)
        }
        // The user or an agent can write at any time: look once more, right before.
        guard paths.allSatisfy({ Self.isSame($0, root, tree) }) else { throw WorktreeError.changedMeanwhile }
        if !committed.isEmpty {
            try await git.write(
                ["--literal-pathspecs", "restore", "--source=HEAD", "--staged", "--worktree", "--"] + committed,
                in: root)
        }
        for path in new where Self.exists(path, in: root) {
            try FileManager.default.removeItem(at: root.appending(path: path))
        }
    }

    /// Takes commits that are not on the server back from the branch of `root`. The caller has them on another branch.
    /// `--keep`: git refuses if a file with open changes is in the way.
    func takeBackCommits(in root: URL, keptOn branch: String) async throws {
        let upstream = try await git.read(
            ["rev-parse", "--verify", "--symbolic-full-name", "@{upstream}"], in: root
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        // Proof that nothing is lost: the other branch has all of them.
        try await git.read(["merge-base", "--is-ancestor", "HEAD", "refs/heads/" + branch], in: root)
        try await git.write(["reset", "--keep", "--quiet", upstream], in: root)
    }
}

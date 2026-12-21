import Foundation

extension WorktreeService {
    /// Local branches that the server deleted and that are in the default branch: nothing is lost without them. Not
    /// the default branch, and not a branch that a worktree has checked out. Empty when git cannot tell.
    public func goneBranches(in repository: URL) async -> [String] {
        guard
            let refs = try? await git.read(
                ["for-each-ref", "--format=%(refname:short)%09%(upstream:track)", "refs/heads/"], in: repository),
            let trees = try? await git.read(["worktree", "list", "--porcelain"], in: repository),
            let main = await defaultBranch(in: repository)
        else { return [] }
        let checkedOut = GoneBranches.checkedOut(trees)
        var result: [String] = []
        for branch in GoneBranches.gone(refs) where branch != main && !checkedOut.contains(branch) {
            for base in ["refs/heads/" + main, "refs/remotes/origin/" + main]
            where (try? await git.read(["merge-base", "--is-ancestor", "refs/heads/" + branch, base], in: repository))
                != nil
            {
                result.append(branch)
                break
            }
        }
        return result
    }

    /// `-d`, never `-D`: git refuses once more if a commit would be lost.
    public func deleteBranch(_ branch: String, in repository: URL) async throws {
        try await git.write(["branch", "-d", "--", branch], in: repository)
    }
}

/// Reads git's lists for `goneBranches`. Pure.
enum GoneBranches {
    /// From `for-each-ref --format=%(refname:short)%09%(upstream:track)`: the branches whose upstream is gone.
    static func gone(_ refs: String) -> [String] {
        refs.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1)
            return parts.count == 2 && parts[1].contains("[gone]") ? String(parts[0]) : nil
        }
    }

    /// From `worktree list --porcelain`: the branches that a worktree has checked out.
    static func checkedOut(_ porcelain: String) -> Set<String> {
        let prefix = "branch refs/heads/"
        return Set(
            porcelain.split(separator: "\n").filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
    }
}

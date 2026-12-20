import Foundation
import Platform
import RunaCore

/// Finds the worktrees of a repository with git, whoever made them.
public struct GitWorktreeLister: WorktreeListing {
    private let git: GitRunner

    public init(git: GitRunner = GitRunner()) {
        self.git = git
    }

    public func worktrees(of folder: URL) async -> [Worktree]? {
        guard let output = try? await git.read(["worktree", "list", "--porcelain", "-z"], in: folder) else {
            return nil
        }
        let worktrees = WorktreeListParser.parse(output)
        return worktrees.isEmpty ? nil : worktrees
    }
}

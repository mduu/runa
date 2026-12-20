import Foundation

/// State of a file compared to the last commit.
public enum GitFileState: String, Sendable, CaseIterable {
    case modified, added, untracked, deleted, renamed, conflicted

    /// The letter in the tree: colour is never the only signal.
    public var letter: String {
        switch self {
        case .modified: "M"
        case .added, .untracked: "A"
        case .deleted: "D"
        case .renamed: "R"
        case .conflicted: "!"
        }
    }
}

public struct GitFileChange: Identifiable, Hashable, Sendable {
    public let path: String
    public let state: GitFileState
    /// The old path of a renamed file.
    public let originalPath: String?

    public init(path: String, state: GitFileState, originalPath: String? = nil) {
        self.path = path
        self.state = state
        self.originalPath = originalPath
    }

    public var id: String { path }
    public var isMarkdown: Bool { MarkdownFile.isMarkdown(path) }
}

/// Branch, distance to the upstream and changed files of one working copy.
public struct RepositoryStatus: Hashable, Sendable {
    public enum Operation: String, Sendable { case rebase, merge }

    public var branch: String?
    public var upstream: String?
    /// Commits ahead of and behind the upstream, as of the last fetch.
    public var ahead: Int
    public var behind: Int
    public var changes: [GitFileChange]
    /// A rebase or merge that waits for the user.
    public var operation: Operation?

    public init(
        branch: String? = nil, upstream: String? = nil, ahead: Int = 0, behind: Int = 0,
        changes: [GitFileChange] = [], operation: Operation? = nil
    ) {
        self.branch = branch
        self.upstream = upstream
        self.ahead = ahead
        self.behind = behind
        self.changes = changes
        self.operation = operation
    }

    public var markdownChanges: [GitFileChange] { changes.filter(\.isMarkdown) }
}

/// Reads the status of a working copy (implemented by `FeatureGit`).
public protocol RepositoryStatusProviding: Sendable {
    func status(of root: URL) async throws -> RepositoryStatus
}

/// Finds the working copies of a repository (implemented by `FeatureWorktrees`).
public protocol WorktreeListing: Sendable {
    /// The main working copy first; `nil` when `folder` is not in a git repository.
    func worktrees(of folder: URL) async -> [Worktree]?
}

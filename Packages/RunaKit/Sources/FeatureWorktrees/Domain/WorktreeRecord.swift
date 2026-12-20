import Foundation

/// A worktree that Runa made. Runa offers only these for removal by itself.
public struct WorktreeRecord: Codable, Identifiable, Hashable, Sendable {
    public let path: String
    /// The main working copy of the repository.
    public let repository: String
    public let branch: String
    public let startCommit: String
    public let created: Date
    public var lastUsed: Date
    /// What the worktree was made for, in the user's words.
    public let purpose: String
    /// The user wants to keep it. Runa does not ask again. `nil` in files of older versions.
    public var isKept: Bool?

    public init(
        path: String, repository: String, branch: String, startCommit: String, created: Date, lastUsed: Date,
        purpose: String
    ) {
        self.path = path
        self.repository = repository
        self.branch = branch
        self.startCommit = startCommit
        self.created = created
        self.lastUsed = lastUsed
        self.purpose = purpose
    }

    public var id: String { path }
    public var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
    public var repositoryURL: URL { URL(fileURLWithPath: repository, isDirectory: true) }
}

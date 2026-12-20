import Foundation

/// A folder the user added: a git repository (with all its worktrees) or a plain folder.
public struct LibraryFolder: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var url: URL
    /// Path of the worktree whose files are shown; `nil` is the main working copy.
    public var currentWorktreePath: String?

    public init(id: UUID = UUID(), url: URL, currentWorktreePath: String? = nil) {
        self.id = id
        self.url = url
        self.currentWorktreePath = currentWorktreePath
    }

    public var name: String { url.lastPathComponent }
}

/// One working copy of a repository.
public struct Worktree: Identifiable, Hashable, Sendable {
    public let url: URL
    /// Short branch name; `nil` when the head is detached.
    public let branch: String?
    public let head: String
    public let isMain: Bool
    public let isLocked: Bool
    /// The folder is gone, git has not pruned the entry yet.
    public let isStale: Bool

    public init(
        url: URL, branch: String?, head: String, isMain: Bool, isLocked: Bool = false, isStale: Bool = false
    ) {
        self.url = url
        self.branch = branch
        self.head = head
        self.isMain = isMain
        self.isLocked = isLocked
        self.isStale = isStale
    }

    public var id: String { url.path }

    /// The branch, or the folder's name when detached.
    public var displayName: String { branch ?? url.lastPathComponent }
}

/// How Runa marks a worktree that it made itself.
public enum WorktreeMark: Hashable, Sendable {
    /// It tidies itself away.
    case madeByRuna
    /// Not used for a week. A removal would lose files or commits, so the user decides.
    case unusedWithWork
}

/// A folder or a Markdown file in the tree of one working copy.
public struct FileNode: Identifiable, Hashable, Sendable {
    /// Path relative to the working copy.
    public let path: String
    public let name: String
    /// `nil` for a file.
    public let children: [FileNode]?

    public init(path: String, name: String, children: [FileNode]? = nil) {
        self.path = path
        self.name = name
        self.children = children
    }

    public var id: String { path }
    public var isFolder: Bool { children != nil }
}

/// A Markdown file in a working copy.
public struct DocumentID: Hashable, Codable, Sendable {
    /// The working copy (or plain folder).
    public let root: URL
    public let path: String

    public init(root: URL, path: String) {
        self.root = root
        self.path = path
    }

    public var url: URL { root.appending(path: path) }
    public var name: String { (path as NSString).lastPathComponent }
}

/// Which files Runa shows and edits.
public enum MarkdownFile {
    public static let extensions: Set<String> = ["md", "markdown"]

    public static func isMarkdown(_ path: String) -> Bool {
        extensions.contains((path as NSString).pathExtension.lowercased())
    }
}

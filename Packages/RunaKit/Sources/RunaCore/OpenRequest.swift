import Foundation

/// What another program asks Runa to show: a folder, or a file at a line or at a heading.
public struct OpenRequest: Equatable, Sendable {
    public static let scheme = "runa"

    public let file: URL
    /// From 1, as programs print it.
    public let line: Int?
    /// The anchor of a heading.
    public let heading: String?
    /// From a `runa://` URL. Each program and each web page can send one, so Runa asks before it adds a folder.
    public let isFromURL: Bool

    public init(file: URL, line: Int? = nil, heading: String? = nil, isFromURL: Bool = false) {
        self.file = file
        self.line = line
        self.heading = heading
        self.isFromURL = isFromURL
    }

    /// Reads a file URL, or `runa://open?path=<absolute path>&line=<n>&heading=<anchor>` from the `runa` command.
    public init?(_ url: URL) {
        if url.isFileURL {
            self.init(file: url)
            return
        }
        guard url.scheme == Self.scheme, url.host() == "open",
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
            let path = items.first(where: { $0.name == "path" })?.value, path.hasPrefix("/")
        else { return nil }
        let value: (String) -> String? = { name in items.first { $0.name == name }?.value }
        self.init(
            file: URL(fileURLWithPath: path),
            line: value("line").flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil },
            heading: value("heading").flatMap { $0.isEmpty ? nil : $0 }, isFromURL: true)
    }
}

/// Which folder Runa adds for a folder that a `runa://` URL names, and if the user must say yes first.
public enum FolderToAdd {
    /// A folder in a repository stands for the repository: the nearest folder upward that has a `.git`. Without
    /// one, it is the folder itself. This needs no git call, so no program of a foreign folder can start.
    public static func root(of folder: URL, hasGit: (URL) -> Bool) -> URL {
        var candidate = folder.standardizedFileURL
        while candidate.path != "/" {
            if hasGit(candidate) { return candidate }
            candidate.deleteLastPathComponent()
        }
        return folder.standardizedFileURL
    }

    /// Runa adds the main worktree of a repository. In a linked worktree, `.git` is a file with the line
    /// `gitdir: <main>/.git/worktrees/<name>`. `gitFile` is its text, nil when `.git` is a folder. A submodule
    /// (`.git/modules/…`) stays the root.
    public static func mainWorktree(of root: URL, gitFile: String?) -> URL {
        guard let line = gitFile?.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("gitdir:") })
        else { return root }
        let path = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
        let gitDirectory = URL(fileURLWithPath: path, relativeTo: root).standardizedFileURL
        let parts = gitDirectory.pathComponents
        guard parts.count >= 4, parts[parts.count - 2] == "worktrees", parts[parts.count - 3] == ".git"
        else { return root }
        return gitDirectory.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    /// `known`: the user's folders and their worktrees. A folder inside a known one is new: it can be a different
    /// repository.
    public static func isNew(_ root: URL, known: [URL]) -> Bool {
        !known.contains { $0.standardizedFileURL.path == root.standardizedFileURL.path }
    }
}

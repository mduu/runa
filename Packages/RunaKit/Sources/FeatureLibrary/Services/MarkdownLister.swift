import Foundation
import Platform
import RunaCore

/// Lists the Markdown files of a working copy as relative paths.
public protocol MarkdownListing: Sendable {
    func files(in root: URL, isGit: Bool) async -> [String]
}

public struct MarkdownLister: MarkdownListing {
    private let git: GitRunner

    public init(git: GitRunner = GitRunner()) {
        self.git = git
    }

    /// In a repository git lists the files, so every ignore rule of the user holds. Else Runa walks the folder.
    public func files(in root: URL, isGit: Bool) async -> [String] {
        let arguments = [
            "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--deduplicate", "--",
            ":(icase)*.md", ":(icase)*.markdown",
        ]
        if isGit, let output = try? await git.read(arguments, in: root) {
            return output.split(separator: "\0").map(String.init).filter {
                // Tracked files that are gone from disk are not shown.
                FileManager.default.fileExists(atPath: root.appending(path: $0).path)
            }
        }
        return await Task.detached(priority: .userInitiated) { Self.walk(root) }.value
    }

    static func walk(_ root: URL) -> [String] {
        let keys: [URLResourceKey] = [.isDirectoryKey]
        guard
            let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: keys, options: [.producesRelativePathURLs])
        else { return [] }
        var result: [String] = []
        for case let url as URL in enumerator {
            let isDirectory = (try? url.resourceValues(forKeys: Set(keys)))?.isDirectory == true
            if isDirectory {
                if [".git", "node_modules"].contains(url.lastPathComponent) { enumerator.skipDescendants() }
            } else if MarkdownFile.isMarkdown(url.lastPathComponent) {
                result.append(url.relativePath)
            }
        }
        return result
    }
}

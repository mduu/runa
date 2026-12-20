import Foundation

/// File access behind a protocol, so that services can be tested with fakes.
public protocol FileSystem: Sendable {
    func read(_ url: URL) throws -> Data
    /// Replaces the content in one step and keeps permissions and extended attributes. The temporary file never
    /// lies in the user's folder.
    func write(_ data: Data, to url: URL) throws
    func exists(_ url: URL) -> Bool
}

public struct LocalFileSystem: FileSystem {
    public init() {}

    public func read(_ url: URL) throws -> Data { try Data(contentsOf: url) }

    public func write(_ data: Data, to url: URL) throws {
        // Follow a link (CLAUDE.md → AGENTS.md): the link must stay a link.
        let target = url.resolvingSymlinksInPath()
        let manager = FileManager.default
        guard manager.fileExists(atPath: target.path) else {
            try data.write(to: target, options: .withoutOverwriting)
            return
        }
        let folder = try manager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true)
        defer { try? manager.removeItem(at: folder) }
        let temporary = folder.appending(path: target.lastPathComponent)
        try data.write(to: temporary)
        _ = try manager.replaceItemAt(target, withItemAt: temporary)
    }

    public func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
}

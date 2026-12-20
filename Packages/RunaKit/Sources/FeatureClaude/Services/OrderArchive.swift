import CryptoKit
import Foundation
import Platform

/// A file that an order changed.
public struct OrderChange: Codable, Identifiable, Hashable, Sendable {
    /// Path from the worktree.
    public let path: String
    public let isNew: Bool
    /// The bytes after the order's last change. Undo touches the file only while it still holds them.
    var digest: String

    public var id: String { path }
}

/// Keeps the bytes of the Markdown files from before an order, in Runa's folder, so that the order can be undone.
public struct OrderArchive: Sendable {
    private let directory: URL
    private let fileSystem: any FileSystem

    public init(
        directory: URL = AppSupport.directory.appending(path: "orders", directoryHint: .isDirectory),
        fileSystem: any FileSystem = LocalFileSystem()
    ) {
        self.directory = directory
        self.fileSystem = fileSystem
    }

    /// Copies the files before the order starts. On APFS a copy shares its blocks, so this is quick and small.
    func begin(_ order: UUID, root: URL, paths: [String]) async throws {
        let folder = folder(of: order)
        try await Task.detached {
            let manager = FileManager.default
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            for path in paths {
                let source = root.appending(path: path).resolvingSymlinksInPath()
                guard manager.fileExists(atPath: source.path) else { continue }
                let target = folder.appending(path: path)
                try manager.createDirectory(
                    at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try manager.copyItem(at: source, to: target)
            }
        }.value
    }

    /// Notes a file that Claude wrote. `before` is the CLI's text, always with LF.
    func record(
        _ path: String, before: String?, in changes: [OrderChange], order: UUID, root: URL
    ) async -> [OrderChange] {
        let base = root.canonical.path + "/"
        let full = URL(fileURLWithPath: path).canonical.path
        guard full.hasPrefix(base) else { return changes }
        let relative = String(full.dropFirst(base.count))
        let copy = folder(of: order).appending(path: relative)
        let fileSystem = fileSystem
        return await Task.detached {
            guard let digest = (try? fileSystem.read(URL(fileURLWithPath: full))).map(Self.digest) else {
                return changes
            }
            var changes = changes
            if let index = changes.firstIndex(where: { $0.path == relative }) {
                changes[index].digest = digest
                return changes
            }
            if let before { Self.correct(copy, with: before) }
            return changes + [OrderChange(path: relative, isNew: before == nil, digest: digest)]
        }.value
    }

    /// The user can type while an order runs. Then the copy is older than what Claude replaced.
    private static func correct(_ copy: URL, with before: String) {
        let old = try? Data(contentsOf: copy)
        let text = old.map { String(decoding: $0, as: UTF8.self) }
        let plain = text?.replacingOccurrences(of: "\r\n", with: "\n")
        guard plain != before, plain != "\u{FEFF}" + before else { return }
        let usesCRLF = text?.contains("\r\n") == true
        let data = Data((usesCRLF ? before.replacingOccurrences(of: "\n", with: "\r\n") : before).utf8)
        try? FileManager.default.createDirectory(
            at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: copy)
    }

    /// The file from before the order.
    public func original(of path: String, order: UUID) -> URL { folder(of: order).appending(path: path) }

    /// Puts the files back. A file that changed after the order stays as it is. Returns the paths that stayed.
    func undo(_ changes: [OrderChange], order: UUID, root: URL) async -> [String] {
        let folder = folder(of: order)
        let fileSystem = fileSystem
        return await Task.detached {
            changes.filter { change in
                let file = root.appending(path: change.path)
                guard let current = try? fileSystem.read(file), Self.digest(current) == change.digest else {
                    return true
                }
                do {
                    if change.isNew {
                        try FileManager.default.trashItem(at: file, resultingItemURL: nil)
                    } else {
                        try fileSystem.write(try Data(contentsOf: folder.appending(path: change.path)), to: file)
                    }
                    return false
                } catch {
                    return true
                }
            }.map(\.path)
        }.value
    }

    /// Keeps only what an undo of the order needs.
    func trim(_ order: UUID, to changes: [OrderChange]) async {
        let folder = folder(of: order)
        let wanted = Set(changes.filter { !$0.isNew }.map(\.path))
        await Task.detached {
            let manager = FileManager.default
            guard !wanted.isEmpty else {
                try? manager.removeItem(at: folder)
                return
            }
            let files = (try? manager.subpathsOfDirectory(atPath: folder.path)) ?? []
            for path in files where !wanted.contains(path) && !wanted.contains(where: { $0.hasPrefix(path + "/") }) {
                try? manager.removeItem(at: folder.appending(path: path))
            }
        }.value
    }

    /// Removes the copies of orders that no chat knows anymore.
    func keepOnly(_ orders: Set<UUID>) async {
        let directory = directory
        await Task.detached {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] {
                guard let id = UUID(uuidString: name), !orders.contains(id) else { continue }
                try? FileManager.default.removeItem(at: directory.appending(path: name))
            }
        }.value
    }

    private func folder(of order: UUID) -> URL {
        directory.appending(path: order.uuidString, directoryHint: .isDirectory)
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

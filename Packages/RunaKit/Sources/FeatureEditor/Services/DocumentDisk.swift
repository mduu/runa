import Foundation
import Platform

/// Reads and writes a document off the main actor.
struct DocumentDisk: Sendable {
    enum SaveResult: Sendable {
        case saved, changed(Data), deleted, failed(String)
    }

    let fileSystem: any FileSystem

    func read(_ url: URL) async -> Data? {
        await Task.detached { try? fileSystem.read(url) }.value
    }

    /// Writes only when the file still holds `base`, so that no change of someone else is lost.
    func save(_ data: Data, to url: URL, replacing base: Data?) async -> SaveResult {
        await Task.detached {
            guard fileSystem.exists(url) else { return .deleted }
            do {
                let current = try fileSystem.read(url)
                if current == data { return .saved }
                guard current == base else { return .changed(current) }
                try fileSystem.write(data, to: url)
                return .saved
            } catch {
                return .failed(error.localizedDescription)
            }
        }.value
    }

    /// Writes a deleted file again. A file that came back is not overwritten. Returns the error message.
    func restore(_ data: Data, to url: URL) async -> String? {
        await Task.detached {
            do {
                guard !fileSystem.exists(url) else { return nil }
                try FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fileSystem.write(data, to: url)
                return nil
            } catch {
                return error.localizedDescription
            }
        }.value
    }
}

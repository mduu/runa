import Foundation
import Synchronization
import Testing

@testable import Platform

struct DirectoryWatcherTests {
    /// A file outside the user's folders is watched alone. Editors and agents replace a file instead of writing it.
    @Test func reportsOneFileAlsoAfterItWasReplaced() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "runa-watch-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.canonical.appending(path: "a.md")
        let other = folder.canonical.appending(path: "b.md")
        try Data("1".utf8).write(to: file)
        let seen = Mutex<[String]>([])
        let watcher = DirectoryWatcher(urls: [file], latency: 0.05) { paths in seen.withLock { $0 += paths } }
        defer { withExtendedLifetime(watcher) {} }
        for text in ["2", "3"] {
            try await Task.sleep(for: .milliseconds(300))
            seen.withLock { $0 = [] }
            try Data(text.utf8).write(to: other)
            try Data(text.utf8).write(to: file, options: .atomic)
            for _ in 0..<100 where !seen.withLock({ $0.contains(file.path) }) {
                try await Task.sleep(for: .milliseconds(50))
            }
            let paths = seen.withLock { $0 }
            #expect(paths.contains(file.path) && !paths.contains(other.path))
        }
    }
}

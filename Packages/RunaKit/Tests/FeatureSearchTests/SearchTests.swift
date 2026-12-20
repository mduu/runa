import Foundation
import RunaCore
import Testing

@testable import FeatureSearch

struct FuzzyMatcherTests {
    private func best(_ query: String, _ paths: [String]) -> String? {
        paths.compactMap { path in
            FuzzyMatcher.score(query, name: (path as NSString).lastPathComponent, path: path).map { (path, $0) }
        }.max { $0.1 < $1.1 }?.0
    }

    @Test func prefersTheNameAndWordStarts() {
        let paths = ["specs/architecture.md", "specs/ux.md", "archive/chapter.md", "README.md"]
        #expect(best("arch", paths) == "specs/architecture.md")
        #expect(best("ux", paths) == "specs/ux.md")
        #expect(best("specs arch", paths) == "specs/architecture.md")
        #expect(best("zzz", paths) == nil)
    }

    @Test func isFastForManyFiles() {
        let paths = (0..<10_000).map { "folder\($0 % 100)/sub/document-\($0).md" }
        let clock = ContinuousClock()
        let time = clock.measure { _ = best("doc99", paths) }
        // The target is 50 ms in a release build. Debug builds are much slower.
        #expect(time < .seconds(2))
    }
}

struct TextSearchTests {
    @Test func findsLinesWithTheirNumber() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "runa-search-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("# Title\r\n\r\nA Worktree here\r\n".utf8).write(to: root.appending(path: "a.md"))
        try Data("nothing\n".utf8).write(to: root.appending(path: "b.md"))
        var results: [SearchFileResult] = []
        let documents = ["a.md", "b.md", "gone.md"].map { DocumentID(root: root, path: $0) }
        for await result in TextSearch.results(for: "worktree", in: documents) { results.append(result) }
        #expect(results.map(\.document.path) == ["a.md"])
        #expect(results.first?.hits.map(\.line) == [2])
        #expect(results.first?.hits.map(\.text) == ["A Worktree here"])
    }
}

struct QuickOpenFilterTests {
    @Test func showsRecentFilesFirstAndCommandsLast() {
        let items: [QuickOpenItem] = [
            .command("Open Commit Sheet", symbol: "x", run: {}),
            .file(id: "a", name: "a.md", path: "a.md", location: "r", open: {}),
            .file(id: "commit", name: "commit.md", path: "commit.md", location: "r", open: {}),
        ]
        #expect(
            QuickOpenFilter.items(items, recent: ["commit"], query: "").map(\.id) == [
                "commit", "command:Open Commit Sheet",
            ])
        #expect(
            QuickOpenFilter.items(items, recent: [], query: "commit").map(\.id) == [
                "commit", "command:Open Commit Sheet",
            ])
    }
}

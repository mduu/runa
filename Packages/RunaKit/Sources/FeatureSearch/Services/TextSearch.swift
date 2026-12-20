import Foundation
import RunaCore

public struct SearchHit: Identifiable, Hashable, Sendable {
    public let document: DocumentID
    /// From 0.
    public let line: Int
    public let text: String

    public var id: String { "\(document.url.path):\(line)" }
}

public struct SearchFileResult: Identifiable, Equatable, Sendable {
    public let document: DocumentID
    public let hits: [SearchHit]

    public var id: String { document.url.path }
}

/// Searches the files on demand. There is no index.
public enum TextSearch {
    static let hitsPerFile = 50

    /// Results arrive as the files are read. A cancelled task stops the search.
    public static func results(for query: String, in documents: [DocumentID]) -> AsyncStream<SearchFileResult> {
        AsyncStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                await withTaskGroup(of: SearchFileResult?.self) { group in
                    var rest = documents[...]
                    for document in rest.prefix(8) { group.addTask { search(query, in: document) } }
                    rest = rest.dropFirst(8)
                    for await result in group {
                        if Task.isCancelled { break }
                        if let result { continuation.yield(result) }
                        if let document = rest.popFirst() { group.addTask { search(query, in: document) } }
                    }
                    group.cancelAll()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func search(_ query: String, in document: DocumentID) -> SearchFileResult? {
        guard !Task.isCancelled, let data = try? Data(contentsOf: document.url) else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        guard text.localizedCaseInsensitiveContains(query) else { return nil }
        var hits: [SearchHit] = []
        // `isNewline` also covers CRLF, which Swift reads as one character.
        for (index, line) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated()
        where line.localizedCaseInsensitiveContains(query) {
            hits.append(SearchHit(document: document, line: index, text: line.trimmingCharacters(in: .whitespaces)))
            if hits.count == hitsPerFile { break }
        }
        return hits.isEmpty ? nil : SearchFileResult(document: document, hits: hits)
    }
}

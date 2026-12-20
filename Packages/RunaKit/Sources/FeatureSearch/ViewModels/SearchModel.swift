import Foundation
import Observation
import RunaCore

/// Full-text search over all current worktrees.
@MainActor
@Observable
public final class SearchModel {
    public var isPresented = false
    public var query = "" {
        didSet { if query != oldValue { start() } }
    }
    public private(set) var results: [SearchFileResult] = []
    public private(set) var isSearching = false

    /// The files to search (wired by the app).
    @ObservationIgnored public var documents: () -> [DocumentID] = { [] }
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    private func start() {
        task?.cancel()
        let query = query.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else {
            results = []
            isSearching = false
            return
        }
        isSearching = true
        task = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            results = []
            let documents = documents()
            let order = Dictionary(
                documents.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
            for await result in TextSearch.results(for: query, in: documents) {
                guard !Task.isCancelled else { return }
                let position = order[result.document] ?? .max
                let index = results.firstIndex { (order[$0.document] ?? .max) > position } ?? results.endIndex
                results.insert(result, at: index)
            }
            if !Task.isCancelled { isSearching = false }
        }
    }
}

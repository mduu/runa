import Foundation
import Observation
import Platform

/// The limits of the Claude subscription. Each run reports them. Runa also asks for them when they are old.
@MainActor
@Observable
public final class ClaudeUsageModel {
    public private(set) var usage: ClaudeUsage?
    public private(set) var isRefreshing = false
    public private(set) var failure: String?
    @ObservationIgnored private let provider: any AgentProvider
    @ObservationIgnored private let store: JSONStore<ClaudeUsage>
    @ObservationIgnored private var lastTry: Date?

    public init(provider: any AgentProvider = ClaudeCodeProvider(), directory: URL = AppSupport.directory) {
        self.provider = provider
        store = JSONStore(name: "usage.json", directory: directory)
        usage = store.load()
    }

    public func report(_ newer: ClaudeUsage) {
        usage = usage.map { $0.merging(newer) } ?? newer
        failure = nil
        if let usage { try? store.save(usage) }
    }

    /// Asks only if the last report, or the last try, is older.
    public func refreshIfOlder(than seconds: TimeInterval) async {
        let last = [usage?.updatedAt, lastTry].compactMap(\.self).max()
        if let last, Date.now.timeIntervalSince(last) < seconds { return }
        await refresh()
    }

    /// The smallest possible request: one word to the smallest model, without tools and without text of the user.
    /// The CLI reports the limits with the answer.
    public func refresh() async {
        guard provider.isInstalled, !isRefreshing else { return }
        isRefreshing = true
        lastTry = .now
        defer { isRefreshing = false }
        let request = AgentRequest(
            task: .text, prompt: "Reply with: ok", systemPrompt: "Answer with one word.",
            directory: FileManager.default.temporaryDirectory, model: "haiku")
        do {
            var hasReport = false
            for try await event in provider.run(request) {
                switch event {
                case .usage(let newer):
                    report(newer)
                    hasReport = true
                case .finished(let text, true): throw AgentError.failed(text)
                default: break
                }
            }
            if !hasReport { failure = String(localized: "Claude Code reported no limits.") }
        } catch {
            failure = error.localizedDescription
        }
    }
}

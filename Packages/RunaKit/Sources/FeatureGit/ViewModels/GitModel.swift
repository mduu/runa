import Foundation
import Observation
import Platform
import RunaCore

/// Runs the git actions, one at a time, each on a click.
@MainActor
@Observable
public final class GitModel {
    public enum Action: Sendable { case commit, pull, push, abort }

    /// What runs now, with the working copy it runs in.
    public private(set) var running: Action?
    public private(set) var startedAt = Date.distantPast
    /// What ended well a moment ago. Many actions are too fast to see them run.
    public private(set) var justDone: Action?
    public var errorMessage: String?
    /// Git cannot rebase with uncommitted changes: the user decides (the working copy).
    public var pullNeedsDecision: URL?
    /// Not everything is committed, so a push would not take it along: the user decides.
    public var pushNeedsDecision: PushDecision?

    public struct PushDecision: Identifiable, Equatable, Sendable {
        public let root: URL
        /// Markdown files that are not committed.
        public let files: [String]
        /// The branch has no commits of its own: the push would publish an empty branch.
        public let isEmptyBranch: Bool
        public var id: String { root.path }
    }

    @ObservationIgnored let service: GitService
    /// Saves open text before an action and refreshes after it (wired by the app).
    @ObservationIgnored public var beforeAction: () async -> Void = {}
    @ObservationIgnored public var afterAction: (URL) async -> Void = { _ in }
    /// The server takes no direct push on this branch: the working copy, and what the server said.
    @ObservationIgnored public var onRefusedPush: ((URL, String) -> Void)?
    @ObservationIgnored private var task: Task<Bool, Never>?
    @ObservationIgnored private var doneTimer: Task<Void, Never>?

    public init(service: GitService = GitService()) {
        self.service = service
    }

    public func pull(_ root: URL, autostash: Bool = false) async {
        await beforeAction()
        if !autostash {
            let changes = (try? await service.status(of: root))?.changes ?? []
            if changes.contains(where: { $0.state != .untracked }) {
                pullNeedsDecision = root
                return
            }
        }
        await run(.pull, in: root) { try await $0.pull(autostash: autostash, in: root) }
    }

    /// `isDecided`: the user knows what stays behind.
    public func push(_ root: URL, isDecided: Bool = false) async {
        if !isDecided {
            await beforeAction()
            if let decision = await service.pushDecision(in: root) {
                pushNeedsDecision = decision
                return
            }
        }
        await run(.push, in: root) { service in
            try await service.push(try await service.status(of: root), in: root)
        }
    }

    public func abortRebase(_ root: URL) async {
        await run(.abort, in: root) { try await $0.abortRebase(in: root) }
    }

    func commit(_ changes: [GitFileChange], message: String, in root: URL) async -> Bool {
        await run(.commit, in: root) { try await $0.commit(changes, message: message, in: root) }
    }

    /// The web page of the repository, `nil` without a remote on the web.
    public func webPage(of root: URL) async -> URL? { await service.webPage(of: root) }

    private func showDone(_ action: Action) {
        justDone = action
        doneTimer?.cancel()
        doneTimer = Task {
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { justDone = nil }
        }
    }

    /// Stops a running pull or push.
    public func cancel() { task?.cancel() }

    @discardableResult
    private func run(
        _ action: Action, in root: URL, _ work: @escaping @Sendable (GitService) async throws -> Void
    ) async -> Bool {
        guard running == nil else { return false }
        running = action
        startedAt = .now
        doneTimer?.cancel()
        justDone = nil
        await beforeAction()
        let service = service
        let task = Task { () -> Bool in
            do {
                // The status in the window can be old: ask git again.
                if action != .abort, try await service.status(of: root).operation != nil {
                    throw GitError.failed(
                        message: String(localized: "A rebase or merge is in progress. Finish it first."))
                }
                try await work(service)
                return true
            } catch {
                if !Task.isCancelled {
                    if action == .push, PushRefusal.isProtectedBranch(error.localizedDescription),
                        let onRefusedPush
                    {
                        onRefusedPush(root, error.localizedDescription)
                    } else {
                        errorMessage = error.localizedDescription
                    }
                }
                return false
            }
        }
        self.task = task
        let succeeded = await task.value
        self.task = nil
        running = nil
        if succeeded { showDone(action) }
        await afterAction(root)
        return succeeded
    }
}

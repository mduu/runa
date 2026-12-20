import Foundation
import Observation
import Platform
import RunaCore

/// Runs the git actions, one at a time, each on a click.
@MainActor
@Observable
public final class GitModel {
    public enum Action: Sendable { case commit, pull, push, fetch, abort }

    /// What runs now, with the working copy it runs in.
    public private(set) var running: Action?
    public private(set) var startedAt = Date.distantPast
    /// What ended well a moment ago. Many actions are too fast to see them run.
    public private(set) var justDone: Action?
    public var errorMessage: String?
    /// Where the error came from.
    public private(set) var errorRoot: URL?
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
    @ObservationIgnored private var quiet: Task<Void, Never>?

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

    /// Asks the server for new commits. It changes no file and no branch of the user.
    public func fetch(_ root: URL) async {
        await run(.fetch, in: root) { try await $0.fetch(in: root) }
    }

    /// The same for several repositories. One that fails does not stop the others.
    public func fetchAll(_ roots: [URL]) async {
        guard running == nil, !roots.isEmpty else { return }
        begin(.fetch)
        await stopQuietFetch()
        let service = service
        var failed: [String] = []
        let task = Task { () -> Bool in
            // A few at a time, to be light on the network.
            for start in stride(from: 0, to: roots.count, by: 4) where !Task.isCancelled {
                await withTaskGroup(of: (URL, String?).self) { group in
                    for root in roots[start..<min(start + 4, roots.count)] {
                        group.addTask {
                            do {
                                try await service.fetch(in: root)
                                return (root, nil)
                            } catch {
                                return (root, error.localizedDescription)
                            }
                        }
                    }
                    for await (root, message) in group {
                        if let message { failed.append("\(root.lastPathComponent): \(message)") }
                    }
                }
            }
            return !Task.isCancelled
        }
        self.task = task
        let finished = await task.value
        self.task = nil
        running = nil
        guard finished else { return }
        if failed.isEmpty {
            showDone(.fetch)
        } else {
            errorMessage = failed.sorted().joined(separator: "\n\n")
            errorRoot = nil
        }
    }

    /// Asks the servers without a click. It blocks nothing and shows no error: the time of the last look tells if it
    /// worked. An action of the user stops it.
    public func fetchQuietly(_ roots: [URL]) async {
        guard running == nil, quiet == nil else { return }
        let service = service
        let task = Task {
            for root in roots where !Task.isCancelled { try? await service.fetch(in: root, isQuiet: true) }
        }
        quiet = task
        await task.value
        quiet = nil
    }

    /// Two fetches in one repository would lock each other out.
    private func stopQuietFetch() async {
        quiet?.cancel()
        await quiet?.value
    }

    /// When Runa or the user last asked the server.
    public func lastLook(of root: URL) async -> ServerLook { await service.lastLook(in: root) }

    public func abortRebase(_ root: URL) async {
        await run(.abort, in: root) { try await $0.abortRebase(in: root) }
    }

    func commit(_ changes: [GitFileChange], message: String, in root: URL) async -> Bool {
        await run(.commit, in: root) { try await $0.commit(changes, message: message, in: root) }
    }

    /// The web page of the repository, `nil` without a remote on the web.
    public func webPage(of root: URL) async -> URL? { await service.webPage(of: root) }

    private func begin(_ action: Action) {
        running = action
        startedAt = .now
        doneTimer?.cancel()
        justDone = nil
    }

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
        begin(action)
        await stopQuietFetch()
        await beforeAction()
        let service = service
        let task = Task { () -> Bool in
            do {
                // The status in the window can be old: ask git again.
                if action != .abort, action != .fetch, try await service.status(of: root).operation != nil {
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
                        errorRoot = root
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

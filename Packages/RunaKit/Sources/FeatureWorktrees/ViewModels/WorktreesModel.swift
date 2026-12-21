import Foundation
import Observation
import Platform
import RunaCore

/// Runa's own worktrees: creates them, remembers them and tidies them up.
@MainActor
@Observable
public final class WorktreesModel {
    /// What a removal on a click would do, for the sheet.
    public struct Removal: Identifiable, Sendable {
        public let worktree: Worktree
        public let repository: URL
        /// `nil`: somebody else made the worktree.
        public let record: WorktreeRecord?
        public let contents: WorktreeContents
        /// Terminal tabs that close with it.
        public let sessions: Int

        public var id: String { worktree.id }
    }

    /// What Runa tidied up by itself, for a note until the user closes it.
    public struct Tidied: Equatable, Sendable {
        /// The branches of the removed worktrees.
        public var worktrees: [String] = []
        /// `branch (repository)`.
        public var branches: [String] = []

        public var isEmpty: Bool { worktrees.isEmpty && branches.isEmpty }
    }

    /// The worktrees that Runa made, the last used one first.
    public private(set) var records: [WorktreeRecord]
    /// Not used for a week, and a removal would lose something.
    public private(set) var offered: Set<String> = []
    /// Nothing is lost without them: merged or empty. They wait for the user's answer.
    public private(set) var finished: [WorktreeRecord] = []
    public private(set) var tidied = Tidied()
    public private(set) var isWorking = false
    public var errorMessage: String?

    /// Wired by the app: the current worktree, one with a terminal tab or an open document.
    @ObservationIgnored public var isInUse: (URL) -> Bool = { _ in true }
    @ObservationIgnored public var sessionCount: (URL) -> Int = { _ in 0 }
    @ObservationIgnored public var afterChange: () async -> Void = {}
    /// The setting *Tidy up by itself*. Off: Runa asks first.
    @ObservationIgnored public var tidiesByItself: () -> Bool = { false }
    /// The repositories in which Runa removes the branches that the server deleted.
    @ObservationIgnored public var repositories: () -> [URL] = { [] }

    @ObservationIgnored let service: WorktreeService
    @ObservationIgnored private let lister: any WorktreeListing
    @ObservationIgnored private let store: JSONStore<[WorktreeRecord]>
    @ObservationIgnored private var lastCleanup: Date?

    /// Runa looks for finished worktrees at most this often by itself.
    private static let cleanupInterval: TimeInterval = 5 * 60

    public init(
        service: WorktreeService = WorktreeService(), lister: any WorktreeListing = GitWorktreeLister(),
        directory: URL = AppSupport.directory
    ) {
        self.service = service
        self.lister = lister
        store = JSONStore(name: "worktrees.json", directory: directory)
        records = store.load() ?? []
    }

    public func record(for root: URL) -> WorktreeRecord? { records.first { $0.path == root.path } }

    /// How the sidebar shows Runa's worktrees.
    public var marks: [String: WorktreeMark] {
        Dictionary(
            records.map { ($0.path, offered.contains($0.path) ? .unusedWithWork : .madeByRuna) },
            uniquingKeysWith: { first, _ in first })
    }

    /// The branch name that the sheet shows before it creates anything.
    public func branchPreview(_ purpose: String) -> String { BranchSlug.branch(for: purpose) }

    // MARK: Create and use

    public func create(for purpose: String, from start: URL, repository: URL) async -> WorktreeRecord? {
        guard !isWorking else { return nil }
        isWorking = true
        defer { isWorking = false }
        do {
            let record = try await service.create(for: purpose, from: start, repository: repository)
            records.insert(record, at: 0)
            save()
            await afterChange()
            return record
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// The time of the last use decides when the cleanup may take a worktree.
    public func markUsed(_ root: URL, now: Date = .now) {
        guard let index = records.firstIndex(where: { $0.path == root.path }) else { return }
        offered.remove(root.path)
        finished.removeAll { $0.path == root.path }
        guard now.timeIntervalSince(records[index].lastUsed) > 60 else { return }
        records[index].lastUsed = now
        save()
    }

    // MARK: A default branch that takes no direct changes

    public func isCommitted(_ path: String, in root: URL) async -> Bool { await service.isCommitted(path, in: root) }

    public func lastSubject(in root: URL) async -> String? { await service.lastSubject(in: root) }

    /// A new worktree with the uncommitted files of the main working copy. They leave the main working copy.
    public func moveChanges(_ paths: [String], for purpose: String, from root: URL, repository: URL) async
        -> WorktreeRecord?
    {
        await makeAndMove(for: purpose, from: root, repository: repository) { service, record in
            try await service.moveChanges(paths, from: root, to: record.url)
        }
    }

    /// A new worktree with the commits that the server refused. The default branch goes back to the server's state.
    public func moveCommits(for purpose: String, from root: URL, repository: URL) async -> WorktreeRecord? {
        await makeAndMove(for: purpose, from: root, repository: repository) { service, record in
            try await service.takeBackCommits(in: root, keptOn: record.branch)
        }
    }

    /// The worktree stays if the second step fails: it can have the only copy of something.
    private func makeAndMove(
        for purpose: String, from root: URL, repository: URL,
        _ move: (WorktreeService, WorktreeRecord) async throws -> Void
    ) async -> WorktreeRecord? {
        guard let record = await create(for: purpose, from: root, repository: repository) else { return nil }
        do {
            try await move(service, record)
        } catch {
            errorMessage = error.localizedDescription
        }
        await afterChange()
        return record
    }

    // MARK: Bring to the main working copy

    public func prepareBring(from source: Worktree, to target: Worktree) async -> BringPlan? {
        do {
            return try await service.prepareBring(from: source, to: target)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    public func bring(_ plan: BringPlan) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            try await service.bring(plan)
            await afterChange()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: Remove on a click

    public func prepareRemoval(of worktree: Worktree, repository: URL) async -> Removal {
        Removal(
            worktree: worktree, repository: repository, record: record(for: worktree.url),
            contents: await service.contents(of: worktree.url), sessions: sessionCount(worktree.url))
    }

    /// Removes what the sheet showed, and nothing that came later.
    public func remove(_ removal: Removal) async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        do {
            guard await service.contents(of: removal.worktree.url) == removal.contents else {
                throw WorktreeError.changedMeanwhile
            }
            if let record = removal.record {
                try await service.remove(record, force: !removal.contents.lostFiles.isEmpty)
                forget(record)
            } else {
                try await service.removeForeign(removal.worktree, repository: removal.repository)
            }
            await afterChange()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    // MARK: Clean up

    /// Looks for Runa's finished worktrees (specs/architecture.md §10.4): the user decides. With *Tidy up by itself*,
    /// Runa does not ask, and `tidyUp` removes them.
    /// - Parameters:
    ///   - isRequested: look now, also if the last time was a moment ago.
    ///   - includesKept: also the ones that the user wanted to keep.
    public func findFinished(isRequested: Bool = false, includesKept: Bool = false, now: Date = .now) async {
        if !isRequested, let lastCleanup, now.timeIntervalSince(lastCleanup) < Self.cleanupInterval { return }
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        lastCleanup = now
        var found: [WorktreeRecord] = []
        for record in records where await isFinished(record, now: now) {
            if includesKept || record.isKept != true { found.append(record) }
        }
        // The user can have opened one of them meanwhile.
        let unused = found.filter { record(for: $0.url) != nil && !isInUse($0.url) }
        guard tidiesByItself() else {
            finished = unused
            return
        }
        await tidyUp(unused, now: now)
    }

    /// Removes worktrees that the user agreed to. Looks at each one again: what is not finished anymore stays.
    public func removeFinished(_ agreed: [WorktreeRecord], now: Date = .now) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        let stayed = await removeEach(agreed, now: now).stayed
        let answered = Set(agreed.map(\.path))
        finished.removeAll { answered.contains($0.path) }
        if !stayed.isEmpty {
            errorMessage = String(
                localized: "These worktrees are in use or have new changes, so they stay: \(stayed.formatted())")
        }
        await afterChange()
    }

    /// Runa does not ask for these again.
    public func keep(_ kept: [WorktreeRecord]) {
        let paths = Set(kept.map(\.path))
        finished.removeAll { paths.contains($0.path) }
        for index in records.indices where paths.contains(records[index].path) { records[index].isKept = true }
        save()
    }

    private func isFinished(_ record: WorktreeRecord, now: Date) async -> Bool {
        // The repository can lie on a disk that is not connected now.
        guard let trees = await lister.worktrees(of: record.repositoryURL) else { return false }
        guard FileManager.default.fileExists(atPath: record.path) else {
            forget(record)
            return false
        }
        guard let worktree = trees.first(where: { $0.url.path == record.path }), !worktree.isLocked else {
            return false
        }
        let contents = await service.contents(of: record.url)
        // After each wait the user can have opened the worktree: ask again, with the latest record.
        switch decide(record, contents, now) {
        case .keep:
            offered.remove(record.path)
            return false
        case .offer:
            offered.insert(record.path)
            return false
        case .finished:
            offered.remove(record.path)
            guard await !service.hasProcess(in: record.url) else { return false }
            return decide(record, contents, now) == .finished
        }
    }

    private func decide(_ record: WorktreeRecord, _ contents: WorktreeContents, _ now: Date) -> CleanupPolicy.Decision {
        guard let latest = self.record(for: record.url) else { return .keep }
        return CleanupPolicy.decide(latest, contents: contents, isInUse: isInUse(latest.url), now: now)
    }

    private func forget(_ record: WorktreeRecord) {
        records.removeAll { $0.path == record.path }
        finished.removeAll { $0.path == record.path }
        offered.remove(record.path)
        save()
    }

    private func save() {
        do {
            try store.save(records)
        } catch {
            RunaLog.logger("worktrees").error("Saving failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// MARK: Tidy up by itself

extension WorktreesModel {
    /// The user read the note.
    public func dismissTidied() { tidied = Tidied() }

    /// Removes the finished worktrees that the user did not keep, then the merged branches that the server deleted.
    /// No question while it works: a *Keep* during the removal would come too late.
    func tidyUp(_ unused: [WorktreeRecord], now: Date) async {
        finished = []
        // The current record: the user can have clicked *Keep* while Runa looked.
        let removed = await removeEach(unused.filter { record(for: $0.url)?.isKept != true }, now: now).removed
        finished = unused.filter { record(for: $0.url) != nil && !isInUse($0.url) }
        var branches: [String] = []
        for repository in repositories() {
            for branch in await service.goneBranches(in: repository) {
                do {
                    try await service.deleteBranch(branch, in: repository)
                    branches.append(branch + " (" + repository.lastPathComponent + ")")
                } catch {
                    RunaLog.logger("worktrees").error("Branch stays: \(error.localizedDescription, privacy: .private)")
                }
            }
        }
        guard !removed.isEmpty || !branches.isEmpty else { return }
        tidied.worktrees += removed
        tidied.branches += branches
        await afterChange()
    }

    /// Looks at each worktree again before it goes: what is not finished anymore stays.
    func removeEach(_ records: [WorktreeRecord], now: Date) async -> (removed: [String], stayed: [String]) {
        var removed: [String] = []
        var stayed: [String] = []
        for record in records {
            do {
                guard await isFinished(record, now: now) else { throw WorktreeError.changedMeanwhile }
                // Without `--force`: git checks once more for files that came meanwhile.
                try await service.remove(record)
                forget(record)
                removed.append(record.branch)
            } catch {
                RunaLog.logger("worktrees").error("Cleanup failed: \(error.localizedDescription, privacy: .private)")
                stayed.append(record.branch)
            }
        }
        return (removed, stayed)
    }
}

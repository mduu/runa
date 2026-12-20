import Foundation

/// What a worktree holds that a removal could lose. Each unknown value counts as a loss.
public struct WorktreeContents: Equatable, Sendable {
    /// Uncommitted files, also new ones. `nil`: git could not tell.
    public var changedFiles: [String]?
    /// Markdown that git ignores, for example `CLAUDE.local.md`. Git removes it with the worktree without a word.
    public var ignoredMarkdown: [String]?
    /// Commits that are on no remote.
    public var unpushedCommits: Int?
    /// Commits that are on no other branch and no remote, as `hash subject`.
    public var ownCommits: [String]?
    public var head: String?
    /// The checked out branch, `nil` when detached.
    public var branch: String?
    /// The branch is in the default branch, as known locally.
    public var isMerged = false
    /// The branch had an upstream, and the remote deleted it.
    public var isUpstreamGone = false

    public init() {}

    public var lostFiles: [String] { (changedFiles ?? []) + (ignoredMarkdown ?? []) }
    var hasNoLooseFiles: Bool { changedFiles?.isEmpty == true && ignoredMarkdown?.isEmpty == true }
}

/// Decides if a worktree is finished (specs/architecture.md §10.4). Pure, and tested as a table.
public enum CleanupPolicy {
    public enum Decision: Equatable, Sendable {
        case keep
        /// Nothing is lost without it. Runa asks if it can remove the worktree.
        case finished
        /// Unused for a long time, but a removal would lose something. The sidebar marks the worktree.
        case offer
    }

    /// Nothing that was used a moment ago goes.
    static let grace: TimeInterval = 60 * 60
    static let emptyAge: TimeInterval = 24 * 60 * 60
    static let offerAge: TimeInterval = 7 * 24 * 60 * 60

    public static func decide(
        _ record: WorktreeRecord, contents: WorktreeContents, isInUse: Bool, now: Date
    ) -> Decision {
        let unused = now.timeIntervalSince(record.lastUsed)
        guard !isInUse, unused > grace else { return .keep }
        let fallback: Decision = unused > offerAge ? .offer : .keep
        // On another branch, or without one, it is not the worktree that Runa made anymore.
        guard contents.hasNoLooseFiles, contents.branch == record.branch else { return fallback }
        let isEmpty = contents.head == record.startCommit && contents.ownCommits?.isEmpty == true
        if isEmpty { return unused > emptyAge ? .finished : .keep }
        let isDone = contents.isMerged || contents.isUpstreamGone
        return isDone && contents.unpushedCommits == 0 ? .finished : fallback
    }
}

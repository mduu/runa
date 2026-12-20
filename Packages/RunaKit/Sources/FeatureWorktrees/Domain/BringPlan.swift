import Foundation
import RunaCore

/// What *Copy Changes to main* would do: the changes of a worktree as uncommitted changes in the main working copy.
public struct BringPlan: Identifiable, Equatable, Sendable {
    public enum Problem: Equatable, Sendable {
        /// The main working copy has everything already, or there is no change.
        case nothingToBring
        /// These files have other changes in the main working copy. Runa does not mix the two.
        case changedThere([String])
        /// The same lines are different in both places.
        case conflict
    }

    public let source: Worktree
    public let target: Worktree
    /// Files that change in the main working copy.
    public let files: [String]
    /// Changed files that are the same in both places.
    public let alreadyThere: [String]
    /// Commits of the worktree that are not in the main working copy.
    public let commits: Int
    public let problem: Problem?

    /// New files.
    let newFiles: [String]
    /// Files that are different from the common commit in both places. git puts the changes together.
    let mergedFiles: [String]

    public var id: String { source.id }
}

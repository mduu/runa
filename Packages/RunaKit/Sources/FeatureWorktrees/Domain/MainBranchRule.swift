import Foundation

/// If a repository takes changes on its default branch directly. The user can decide it for each repository.
public enum MainBranchRule: String, Codable, Sendable, CaseIterable {
    /// Runa looks at the history, and learns from a push that the server refused.
    case automatic
    /// Changes go to a branch, and from there through a pull request.
    case protected
    case open
}

/// Reads from the subjects of the last commits if they came through pull requests.
enum PullRequestHint {
    /// Fewer commits say nothing.
    static let minimum = 10
    static let share = 0.8

    static func usesPullRequests(_ subjects: [String]) -> Bool {
        guard subjects.count >= minimum else { return false }
        let found = subjects.count { subject in
            // GitHub (squash and merge), Azure DevOps, GitLab.
            subject.contains(/\(#\d+\)$/) || subject.hasPrefix("Merge pull request #")
                || subject.contains(/^Merged PR \d+/) || subject.contains(/\(!\d+\)$/)
                || subject.contains(/^Merge branch '.+' into\s/)
        }
        return Double(found) >= Double(subjects.count) * share
    }
}

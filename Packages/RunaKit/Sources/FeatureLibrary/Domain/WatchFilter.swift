import Foundation

/// Decides what a changed path means (pure).
enum WatchFilter {
    enum Effect: Equatable { case none, files, repository }

    /// Folders that tools write to all the time and that hold no specs.
    private static let noisy = ["/.build/", "/node_modules/", "/DerivedData/", "/.git/objects/"]

    static func effect(of path: String) -> Effect {
        if noisy.contains(where: path.contains) { return .none }
        guard let range = path.range(of: "/.git/") else {
            return path.hasSuffix("/.git") ? .none : .files
        }
        let inside = path[range.upperBound...]
        // A lock file comes and goes with every git call.
        if inside.hasSuffix(".lock") { return .none }
        let name = inside.split(separator: "/").last ?? ""
        let matters =
            ["HEAD", "index", "packed-refs", "FETCH_HEAD", "MERGE_HEAD"].contains(String(name))
            || inside.hasPrefix("refs/") || inside.hasPrefix("worktrees") || inside.hasPrefix("rebase-")
        return matters ? .repository : .none
    }
}

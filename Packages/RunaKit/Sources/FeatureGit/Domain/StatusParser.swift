import Foundation
import RunaCore

/// Reads `git status --porcelain=v2 --branch -z`.
public enum StatusParser {
    public static func parse(_ output: String) -> RepositoryStatus {
        var status = RepositoryStatus()
        var entries = output.split(separator: "\0").map(String.init)[...]
        while let entry = entries.popFirst() {
            switch entry.first {
            case "#": readHeader(entry, into: &status)
            case "1":
                // 1 XY sub mH mI mW hH hI path
                if let path = field(8, of: entry) {
                    status.changes.append(GitFileChange(path: path, state: state(entry)))
                }
            case "2":
                // 2 XY sub mH mI mW hH hI Xscore path, then the old path as an entry of its own
                let original = entries.popFirst()
                // A copy (`status.renames=copies`) leaves the old file alone: it is a new file.
                if let path = field(9, of: entry) {
                    let isRename = field(8, of: entry)?.hasPrefix("R") == true
                    status.changes.append(
                        GitFileChange(
                            path: path, state: isRename ? .renamed : .added, originalPath: isRename ? original : nil))
                }
            case "u":
                // u XY sub m1 m2 m3 mW h1 h2 h3 path
                if let path = field(10, of: entry) {
                    status.changes.append(GitFileChange(path: path, state: .conflicted))
                }
            case "?": status.changes.append(GitFileChange(path: String(entry.dropFirst(2)), state: .untracked))
            default: break
            }
        }
        return withoutGoneUpstream(status, output)
    }

    /// An upstream without counts is gone on the server: the commits are not pushed, the branch must be published.
    private static func withoutGoneUpstream(_ status: RepositoryStatus, _ output: String) -> RepositoryStatus {
        var status = status
        if !output.contains("# branch.ab ") { status.upstream = nil }
        return status
    }

    private static func readHeader(_ line: String, into status: inout RepositoryStatus) {
        let parts = line.split(separator: " ")
        guard parts.count >= 3 else { return }
        switch parts[1] {
        case "branch.head": status.branch = parts[2] == "(detached)" ? nil : String(parts[2])
        case "branch.upstream": status.upstream = String(parts[2])
        case "branch.ab" where parts.count >= 4:
            status.ahead = Int(parts[2].dropFirst()) ?? 0
            status.behind = Int(parts[3].dropFirst()) ?? 0
        default: break
        }
    }

    /// The rest of the line from the field with this index: a path may hold spaces.
    private static func field(_ index: Int, of entry: String) -> String? {
        let parts = entry.split(separator: " ", maxSplits: index, omittingEmptySubsequences: false)
        return parts.count > index ? String(parts[index]) : nil
    }

    private static func state(_ entry: String) -> GitFileState {
        let codes = entry.dropFirst(2).prefix(2)
        if codes.contains("D") { return .deleted }
        if codes.contains("A") { return .added }
        return .modified
    }
}

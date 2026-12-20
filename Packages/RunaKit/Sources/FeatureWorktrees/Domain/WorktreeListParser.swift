import Foundation
import RunaCore

/// Reads `git worktree list --porcelain -z`.
public enum WorktreeListParser {
    public static func parse(_ output: String) -> [Worktree] {
        var result: [Worktree] = []
        var fields: [String: String] = [:]

        func finish() {
            defer { fields = [:] }
            guard let path = fields["worktree"], fields["bare"] == nil else { return }
            let branch = fields["branch"].map { name in
                name.hasPrefix("refs/heads/") ? String(name.dropFirst("refs/heads/".count)) : name
            }
            result.append(
                Worktree(
                    url: URL(fileURLWithPath: path, isDirectory: true), branch: branch, head: fields["HEAD"] ?? "",
                    isMain: result.isEmpty, isLocked: fields["locked"] != nil, isStale: fields["prunable"] != nil))
        }

        for line in output.split(separator: "\0", omittingEmptySubsequences: false) {
            if line.isEmpty {
                finish()
                continue
            }
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
            fields[String(parts[0])] = parts.count > 1 ? String(parts[1]) : ""
        }
        finish()
        return result
    }
}

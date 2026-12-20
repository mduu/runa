import Foundation

/// One commit in the history of a file.
public struct FileCommit: Identifiable, Hashable, Sendable {
    public let hash: String
    public let author: String
    public let date: Date
    public let subject: String
    /// Lines. `nil` for a binary file.
    public let added: Int?
    public let removed: Int?
    /// The path in this commit, from the top of the repository.
    public let path: String
    /// Set when the commit renamed the file.
    public let oldPath: String?

    public var id: String { hash }
    public var shortHash: String { String(hash.prefix(7)) }
}

/// Reads `git log -z --numstat` with `FileHistoryParser.format`.
enum FileHistoryParser {
    static let format = "%x01%H%x02%an%x02%at%x02%s"

    static func parse(_ output: String) -> [FileCommit] {
        output.split(separator: "\u{1}").compactMap { entry in
            let parts = entry.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
            let head = parts[0].split(separator: "\u{2}", maxSplits: 3, omittingEmptySubsequences: false)
                .map(String.init)
            guard head.count == 4, let seconds = TimeInterval(head[2]), parts.count > 1 else { return nil }
            let numbers = parts[1].trimmingCharacters(in: .newlines)
                .split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            guard numbers.count == 3 else { return nil }
            // A rename has an empty path here, then the old and the new one.
            let isRename = numbers[2].isEmpty && parts.count > 3
            return FileCommit(
                hash: head[0], author: head[1], date: Date(timeIntervalSince1970: seconds), subject: head[3],
                added: Int(numbers[0]), removed: Int(numbers[1]), path: isRename ? parts[3] : numbers[2],
                oldPath: isRename ? parts[2] : nil)
        }
    }
}

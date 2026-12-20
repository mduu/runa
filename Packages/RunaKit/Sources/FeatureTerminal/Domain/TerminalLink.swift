import Foundation

/// A file that the terminal printed, for example `specs/ux.md:12`.
public struct TerminalLink: Equatable, Sendable {
    public let file: URL
    /// From 1, as programs print it.
    public let line: Int?

    /// Finds the file for a link. The text is untrusted: only a file that exists gives a result. A relative path
    /// starts in one of the folders, the first one that has the file wins.
    static func find(
        _ text: String, in folders: [URL],
        exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    ) -> TerminalLink? {
        var text = text
        if text.hasPrefix("file://") {
            guard let url = URL(string: text), ["", "localhost"].contains(url.host() ?? "") else { return nil }
            text = url.path
        } else if text.contains("://") {
            return nil
        }
        for (path, line) in readings(of: text) where !path.isEmpty {
            let expanded = (path as NSString).expandingTildeInPath
            let candidates =
                expanded.hasPrefix("/")
                ? [URL(fileURLWithPath: expanded)] : folders.map { $0.appending(path: expanded).standardizedFileURL }
            if let file = candidates.first(where: exists) { return TerminalLink(file: file, line: line) }
        }
        return nil
    }

    /// The word at a column, for a bare file name such as `README.md`: the terminal itself finds only paths with a `/`.
    static func name(in line: String, at column: Int) -> String? {
        let characters = Array(line)
        let isEnd: (Character) -> Bool = { $0.isWhitespace || "\"'`()[]{}<>|,;│".contains($0) }
        guard characters.indices.contains(column), !isEnd(characters[column]) else { return nil }
        let start = characters[..<column].lastIndex(where: isEnd).map { $0 + 1 } ?? 0
        let end = characters[column...].firstIndex(where: isEnd) ?? characters.count
        var word = String(characters[start..<end])
        while let last = word.last, ".:".contains(last) { word.removeLast() }
        return word.isEmpty || word.contains("/") ? nil : word
    }

    /// `a.md:12:3` can be a name, or a name with a line and a column. `a/` and `b/` come from `git diff`.
    private static func readings(of text: String) -> [(path: String, line: Int?)] {
        var result: [(String, Int?)] = [(text, nil)]
        if let match = text.wholeMatch(of: /(.+?):(\d+)(?::\d+)?:?/) {
            result.append((String(match.1), Int(match.2)))
        }
        let plain = result.filter { $0.0.hasPrefix("a/") || $0.0.hasPrefix("b/") }
        return result + plain.map { (String($0.0.dropFirst(2)), $0.1) }
    }
}

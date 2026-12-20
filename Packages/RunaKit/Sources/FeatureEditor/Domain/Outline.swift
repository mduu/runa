import Foundation

/// A heading of a document.
public struct OutlineItem: Identifiable, Equatable, Sendable {
    public let id: Int
    public let level: Int
    public let title: String
    /// The heading's line in UTF-16 units of the document.
    public let range: NSRange
    /// The anchor as GitHub makes it (`file.md#anchor`).
    public let anchor: String
}

/// Finds the headings (`#` to `######`). Frontmatter and fenced code are skipped.
public enum Outline {
    public static func items(in text: String) -> [OutlineItem] {
        let source = text as NSString
        var result: [OutlineItem] = []
        var anchors: [String: Int] = [:]
        var fence: (mark: Character, length: Int)?
        var location = (Frontmatter(text).block as NSString).length
        while location < source.length {
            let full = source.lineRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(full)
            let line = source.substring(with: full).trimmingCharacters(in: .newlines)
            let trimmed = line.drop { $0 == " " }
            if let mark = trimmed.first, mark == "`" || mark == "~" {
                let length = trimmed.prefix { $0 == mark }.count
                if let open = fence {
                    let closes =
                        mark == open.mark && length >= open.length
                        && trimmed.dropFirst(length).allSatisfy(\.isWhitespace)
                    if closes { fence = nil }
                    continue
                } else if length >= 3 {
                    fence = (mark, length)
                    continue
                }
            }
            guard fence == nil, line.count - trimmed.count < 4, let heading = heading(trimmed) else { continue }
            let base = anchor(for: heading.title)
            let count = anchors[base, default: 0]
            anchors[base] = count + 1
            result.append(
                OutlineItem(
                    id: result.count, level: heading.level, title: heading.title, range: full,
                    anchor: count == 0 ? base : "\(base)-\(count)"))
        }
        return result
    }

    private static func heading(_ line: Substring) -> (level: Int, title: String)? {
        let level = line.prefix { $0 == "#" }.count
        guard (1...6).contains(level) else { return nil }
        let rest = line.dropFirst(level)
        guard rest.first == " " || rest.first == "\t" else { return nil }
        var title = rest.trimmingCharacters(in: .whitespaces)
        // A closing run of # is not part of the title.
        if let end = title.range(of: #"(^|\s)#+$"#, options: .regularExpression) {
            title.removeSubrange(end)
        }
        title = title.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #"[`*]"#, with: "", options: .regularExpression)
        return title.isEmpty ? nil : (level, title)
    }

    static func anchor(for title: String) -> String {
        String(
            title.lowercased().compactMap { character in
                if character == " " { return "-" }
                return character.isLetter || character.isNumber || character == "-" || character == "_"
                    ? character : nil
            })
    }
}

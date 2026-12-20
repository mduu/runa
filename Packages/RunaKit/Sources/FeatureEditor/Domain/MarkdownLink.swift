import Foundation
import RunaCore

/// Where a link in a document leads.
public enum LinkDestination: Equatable, Sendable {
    /// A heading in the same document.
    case heading(String)
    case file(URL, heading: String?)
    /// Opens in the default app: only `http`, `https` and `mailto`.
    case external(URL)
    case unsupported(String)
}

public enum MarkdownLink {
    /// The target of the link at a position, or `nil` when there is none.
    static func target(at location: Int, in text: String) -> String? {
        let source = text as NSString
        guard location >= 0, location < source.length else { return nil }
        let lineRange = source.lineRange(for: NSRange(location: location, length: 0))
        let line = source.substring(with: lineRange)
        let position = location - lineRange.location
        let whole = NSRange(location: 0, length: (line as NSString).length)
        func matches(_ pattern: String) -> [NSTextCheckingResult] {
            (try? NSRegularExpression(pattern: pattern))?.matches(in: line, range: whole) ?? []
        }
        guard !matches(#"`[^`\n]+`"#).contains(where: { NSLocationInRange(position, $0.range) && !isLabel($0, line) })
        else { return nil }
        let inline = #"(?<!!)\[(?:[^\[\]]|\[[^\[\]]*\])*\]\(\s*(?:<([^>]+)>|([^)\s]+))[^)]*\)"#
        if let match = matches(inline).first(where: { NSLocationInRange(position, $0.range) }) {
            let range = match.range(at: 1).location == NSNotFound ? match.range(at: 2) : match.range(at: 1)
            return (line as NSString).substring(with: range)
        }
        let html = #"<a\s[^>]*?\bhref\s*=\s*(?:"([^"]+)"|'([^']+)')[^>]*>.*?</a>"#
        if let match = matches(html).first(where: { NSLocationInRange(position, $0.range) }) {
            let range = match.range(at: 1).location == NSNotFound ? match.range(at: 2) : match.range(at: 1)
            return (line as NSString).substring(with: range)
        }
        if let match = matches(#"(https?://|mailto:)[^\s<>)\]]+"#).first(where: {
            NSLocationInRange(position, $0.range)
        }) {
            return (line as NSString).substring(with: match.range)
        }
        return nil
    }

    /// A code span that is the label of a link (``[`ux.md`](ux.md)``) is part of the link.
    private static func isLabel(_ code: NSTextCheckingResult, _ line: String) -> Bool {
        let line = line as NSString
        let before =
            code.range.location > 0 ? line.substring(with: NSRange(location: code.range.location - 1, length: 1)) : ""
        return before == "["
    }

    public static func resolve(_ target: String, from document: DocumentID) -> LinkDestination {
        if target.hasPrefix("#") { return .heading(String(target.dropFirst())) }
        if let url = URL(string: target), let scheme = url.scheme?.lowercased() {
            return ["http", "https", "mailto"].contains(scheme) ? .external(url) : .unsupported(target)
        }
        let parts = target.split(separator: "#", maxSplits: 1).map(String.init)
        let path = parts[0].removingPercentEncoding ?? parts[0]
        let heading = parts.count > 1 ? parts[1].removingPercentEncoding ?? parts[1] : nil
        let url: URL
        if path.hasPrefix("/") {
            // GitHub reads a leading slash as the root of the repository.
            let inRepository = document.root.appending(path: String(path.dropFirst()))
            let isThere = FileManager.default.fileExists(atPath: inRepository.path)
            url = isThere ? inRepository : URL(fileURLWithPath: path)
        } else {
            url = document.url.deletingLastPathComponent().appending(path: path)
        }
        return .file(url.standardizedFileURL, heading: heading)
    }
}

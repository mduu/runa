import Foundation

/// A passage that a reader sees as one: a heading, a paragraph, a list item, a table, a block of code.
struct MarkdownPassage: Sendable {
    enum Kind: Equatable, Sendable {
        case heading(Int)
        case paragraph
        case item(marker: String, level: Int)
        case quote
        case code
        case table
        case rule
    }

    let kind: Kind
    /// Without the marks of the block.
    var text: String
    /// From 0.
    let line: Int

    /// Equal passages have equal keys. A new number in front of a list item is not a change.
    var key: String { "\(name)|\(text)" }

    private var name: String {
        switch kind {
        case .heading(let level): "h\(level)"
        case .paragraph: "p"
        case .item(let marker, let level): "i\(level)\(marker.first?.isNumber == true ? "1" : marker)"
        case .quote: "q"
        case .code: "c"
        case .table: "t"
        case .rule: "r"
        }
    }

    static func similarity(_ lhs: MarkdownPassage, _ rhs: MarkdownPassage) -> Double {
        // A paragraph can become a list item, but code never becomes a heading.
        func group(_ kind: Kind) -> Int {
            switch kind {
            case .heading: 0
            case .paragraph, .item, .quote: 1
            case .code: 2
            case .table: 3
            case .rule: 4
            }
        }
        guard group(lhs.kind) == group(rhs.kind) else { return 0 }
        if lhs.text == rhs.text { return 1 }
        return InlineChanges.similarity(lhs.text, rhs.text)
    }

    // MARK: Split

    static func split(_ text: String) -> [MarkdownPassage] {
        var splitter = Splitter(lines: text.components(separatedBy: "\n"))
        return splitter.run()
    }

    /// The cells of a table, without the line below the header.
    static func rows(_ table: String) -> [[String]] {
        table.components(separatedBy: "\n").compactMap { line in
            var row = line.trimmingCharacters(in: .whitespaces)
            if row.hasPrefix("|") { row.removeFirst() }
            if row.hasSuffix("|"), !row.hasSuffix("\\|") { row.removeLast() }
            let cells = row.replacingOccurrences(of: "\\|", with: "\u{1}").components(separatedBy: "|").map {
                $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{1}", with: "|")
            }
            let isLine = cells.allSatisfy { !$0.isEmpty && $0.allSatisfy { "-: ".contains($0) } }
            return isLine ? nil : cells
        }
    }

    private struct Splitter {
        let lines: [String]
        var index = 0
        var result: [MarkdownPassage] = []

        init(lines: [String]) { self.lines = lines }

        mutating func run() -> [MarkdownPassage] {
            if lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") {
                add(.code, lines[0...end].joined(separator: "\n"), from: 0)
                index = end + 1
            }
            while index < lines.count { next() }
            return result
        }

        private mutating func add(_ kind: Kind, _ text: String, from line: Int) {
            result.append(MarkdownPassage(kind: kind, text: text, line: line))
        }

        private mutating func take(while belongs: (String) -> Bool) -> String {
            let start = index
            index += 1
            while index < lines.count, belongs(lines[index]) { index += 1 }
            return lines[start..<index].joined(separator: "\n")
        }

        private mutating func next() {
            let start = index
            let line = lines[index]
            let content = line.trimmingCharacters(in: .whitespaces)
            if content.isEmpty {
                index += 1
            } else if content.hasPrefix("```") || content.hasPrefix("~~~") {
                takeFence(String(content.prefix(3)))
            } else if let match = content.wholeMatch(of: /(#{1,6})\s+(.*?)\s*#*/) {
                index += 1
                add(.heading(match.1.count), String(match.2), from: start)
            } else if content.wholeMatch(of: /-{3,}|\*{3,}|_{3,}/) != nil {
                index += 1
                add(.rule, "", from: start)
            } else if content.hasPrefix("|") {
                add(.table, take { $0.trimmingCharacters(in: .whitespaces).hasPrefix("|") }, from: start)
            } else if content.hasPrefix(">") {
                let text = take { $0.trimmingCharacters(in: .whitespaces).hasPrefix(">") }
                add(.quote, text.replacing(/(?m)^\s*(?:>\s?)+/, with: ""), from: start)
            } else if Self.isHTML(content) {
                add(.code, take { !$0.allSatisfy(\.isWhitespace) }, from: start)
            } else if let item = Self.item(line) {
                let more = take { !$0.allSatisfy(\.isWhitespace) && Self.isContinuation($0) }
                    .components(separatedBy: "\n").dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }
                add(item.kind, ([item.text] + more).joined(separator: "\n"), from: start)
            } else {
                add(.paragraph, take(while: Self.isContinuation), from: start)
            }
        }

        private mutating func takeFence(_ fence: String) {
            let start = index
            let rest = lines[(index + 1)...]
            let end = rest.firstIndex { $0.trimmingCharacters(in: .whitespaces).hasPrefix(fence) } ?? lines.count - 1
            index = end + 1
            add(.code, lines[start...end].joined(separator: "\n"), from: start)
        }

        private static func item(_ line: String) -> (kind: Kind, text: String)? {
            guard let match = line.wholeMatch(of: /(\s*)([-*+]|\d{1,9}[.)])\s+(\[[ xX]\]\s+)?(.*)/) else { return nil }
            let indent = match.1.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            let marker =
                if let box = match.3 { box.lowercased().contains("x") ? "☑" : "☐" } else {
                    match.2.first?.isNumber == true ? String(match.2) : "•"
                }
            return (.item(marker: marker, level: indent / 2), String(match.4))
        }

        /// A line that starts a block of HTML, and not a text that begins with a tag.
        private static func isHTML(_ content: String) -> Bool {
            content.prefixMatch(of: /<(?:!--|\/?[A-Za-z][A-Za-z0-9-]*[\s\/>])/) != nil && content.hasSuffix(">")
        }

        /// The line goes on with the passage above it.
        private static func isContinuation(_ line: String) -> Bool {
            let content = line.trimmingCharacters(in: .whitespaces)
            return !content.isEmpty && item(line) == nil && !isHTML(content)
                && content.prefixMatch(of: /#{1,6}\s|```|~~~|>|\||(?:-{3,}|\*{3,}|_{3,})$/) == nil
        }
    }
}

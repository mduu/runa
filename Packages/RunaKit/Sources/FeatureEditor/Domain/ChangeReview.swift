import Foundation

/// What happened to a part of the text.
enum ChangeKind: Equatable, Sendable { case same, added, removed, changed }

/// A piece of a line with the same look. Never `.changed`.
struct InlinePiece: Equatable, Sendable {
    let text: AttributedString
    let kind: ChangeKind
}

/// Two versions of a document as one page: each passage once, with what is new and what is gone.
struct ChangeReview: Equatable, Sendable {
    struct Line: Equatable, Sendable {
        let text: String
        let kind: ChangeKind
    }

    struct Row: Equatable, Sendable {
        let cells: [[InlinePiece]]
        let kind: ChangeKind
    }

    enum Content: Equatable, Sendable {
        case heading(Int, [InlinePiece])
        case paragraph([InlinePiece])
        case item(marker: String, level: Int, [InlinePiece])
        case quote([InlinePiece])
        /// Also frontmatter, raw HTML and diagrams.
        case code([Line])
        case table([Row])
        case rule
    }

    struct Block: Identifiable, Equatable, Sendable {
        let id: Int
        let kind: ChangeKind
        let content: Content
        /// From 0, in the new text. For a removed passage, the place where it was.
        let line: Int
        /// For the size on the overview.
        let weight: Int
    }

    private(set) var blocks: [Block] = []

    func count(_ kind: ChangeKind) -> Int { blocks.count { $0.kind == kind } }
    var hasChanges: Bool { blocks.contains { $0.kind != .same } }

    /// The first block of each group of changes.
    var stops: [Int] {
        blocks.indices.filter { blocks[$0].kind != .same && ($0 == 0 || blocks[$0 - 1].kind == .same) }
    }

    init(from old: String, to new: String) {
        let (before, after) = (MarkdownPassage.split(old), MarkdownPassage.split(new))
        var line = 0
        for pair in SequencePairing.pairs(before, after, key: \.key, similarity: MarkdownPassage.similarity) {
            line = pair.new?.line ?? line
            let kind: ChangeKind =
                switch (pair.old, pair.new) {
                case (nil, _): .added
                case (_, nil): .removed
                case (let old?, let new?): old.key == new.key ? .same : .changed
                }
            guard let passage = pair.new ?? pair.old else { continue }
            blocks.append(
                Block(
                    id: blocks.count, kind: kind, content: Self.content(of: passage, old: pair.old, kind: kind),
                    line: line, weight: passage.text.count + 30))
        }
    }

    private static func content(of passage: MarkdownPassage, old: MarkdownPassage?, kind: ChangeKind) -> Content {
        let before = old?.text ?? ""
        func pieces() -> [InlinePiece] { InlineChanges.pieces(from: before, to: passage.text, kind: kind) }
        switch passage.kind {
        case .heading(let level): return .heading(level, pieces())
        case .paragraph: return .paragraph(pieces())
        case .item(let marker, let level): return .item(marker: marker, level: level, pieces())
        case .quote: return .quote(pieces())
        case .rule: return .rule
        case .code:
            guard kind == .changed else { return .code(lines(passage.text).map { Line(text: $0, kind: kind) }) }
            let pairs = SequencePairing.pairs(lines(before), lines(passage.text), key: \.self) { _, _ in 0 }
            return .code(
                pairs.map {
                    Line(text: $0.new ?? $0.old ?? "", kind: $0.old == nil ? .added : $0.new == nil ? .removed : .same)
                })
        case .table: return .table(rows(from: before, to: passage.text, kind: kind))
        }
    }

    private static func lines(_ text: String) -> [String] { text.components(separatedBy: "\n") }

    /// The first cell often names the row.
    private static func rowSimilarity(_ old: [String], _ new: [String]) -> Double {
        let words = InlineChanges.similarity(old.joined(separator: " "), new.joined(separator: " "))
        return old.first == new.first && old.first?.isEmpty == false ? max(0.6, words) : words
    }

    private static func rows(from old: String, to new: String, kind: ChangeKind) -> [Row] {
        func row(_ cells: [String], _ kind: ChangeKind) -> Row {
            Row(cells: cells.map { InlineChanges.pieces(from: "", to: $0, kind: kind) }, kind: kind)
        }
        guard kind == .changed else { return MarkdownPassage.rows(new).map { row($0, kind) } }
        return SequencePairing.pairs(
            MarkdownPassage.rows(old), MarkdownPassage.rows(new), key: \.self,
            similarity: rowSimilarity
        ).map { pair in
            switch (pair.old, pair.new) {
            case (let before?, let after?) where before != after:
                let cells = (0..<max(before.count, after.count)).map { index in
                    let (first, second) = (
                        index < before.count ? before[index] : "", index < after.count ? after[index] : ""
                    )
                    return InlineChanges.pieces(from: first, to: second, kind: first == second ? .same : .changed)
                }
                return Row(cells: cells, kind: .changed)
            case (_, let after?): return row(after, pair.old == nil ? .added : .same)
            case (let before, nil): return row(before ?? [], .removed)
            }
        }
    }
}

/// Changes inside one passage, word by word. It compares the text as the reader sees it, with its look.
enum InlineChanges {
    private struct Token: Hashable {
        let text: String
        let look: String
    }

    static func pieces(from old: String, to new: String, kind: ChangeKind) -> [InlinePiece] {
        guard kind == .changed else { return [InlinePiece(text: rendered(new), kind: kind)] }
        let (before, after) = (tokens(rendered(old)), tokens(rendered(new)))
        var pairs = SequencePairing.pairs(before, after, key: \.token) { _, _ in 0 }
        // A space between two changed words would cut the change into bits.
        for index in pairs.indices.dropFirst().dropLast() {
            guard let same = pairs[index].old, pairs[index].new != nil, same.token.text.allSatisfy(\.isWhitespace),
                pairs[index - 1].isChange, pairs[index + 1].isChange
            else { continue }
            pairs[index].isSplit = true
        }
        var result: [InlinePiece] = []
        var (removed, added) = (AttributedString(), AttributedString())
        func flush() {
            if !removed.characters.isEmpty { result.append(InlinePiece(text: removed, kind: .removed)) }
            if !added.characters.isEmpty { result.append(InlinePiece(text: added, kind: .added)) }
            (removed, added) = (AttributedString(), AttributedString())
        }
        for pair in pairs {
            if let new = pair.new, pair.old != nil, !pair.isSplit {
                flush()
                if let last = result.last, last.kind == .same {
                    result[result.count - 1] = InlinePiece(text: last.text + new.text, kind: .same)
                } else {
                    result.append(InlinePiece(text: new.text, kind: .same))
                }
            } else {
                if let old = pair.old { removed += old.text }
                if let new = pair.new { added += new.text }
            }
        }
        flush()
        return result
    }

    /// The share of words that both texts have, 0…1.
    static func similarity(_ lhs: String, _ rhs: String) -> Double {
        func words(_ text: String) -> [Substring: Int] {
            text.split { !$0.isLetter && !$0.isNumber }.reduce(into: [:]) { $0[$1, default: 0] += 1 }
        }
        let (left, right) = (words(lhs), words(rhs))
        let total = left.values.reduce(0, +) + right.values.reduce(0, +)
        guard total > 0 else { return 0 }
        return 2 * Double(left.reduce(0) { $0 + min($1.value, right[$1.key] ?? 0) }) / Double(total)
    }

    private static func rendered(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    private static func tokens(_ text: AttributedString) -> [(token: Token, text: AttributedString)] {
        var result: [(token: Token, text: AttributedString)] = []
        for run in text.runs {
            let look = "\(run.inlinePresentationIntent?.rawValue ?? 0)|\(run.link?.absoluteString ?? "")"
            var start = run.range.lowerBound
            while start < run.range.upperBound {
                let kind = kind(of: text.characters[start])
                var end = text.characters.index(after: start)
                // Signs stand alone, words and spaces run on.
                while kind != 2, end < run.range.upperBound, self.kind(of: text.characters[end]) == kind {
                    end = text.characters.index(after: end)
                }
                let part = AttributedString(text[start..<end])
                result.append((Token(text: String(part.characters), look: look), part))
                start = end
            }
        }
        return result
    }

    private static func kind(of character: Character) -> Int {
        character.isWhitespace ? 0 : character.isLetter || character.isNumber ? 1 : 2
    }
}

import Foundation
import Testing

@testable import FeatureEditor

struct ChangeReviewTests {
    /// `=`, `+`, `-` or `~` and the text. Changed words stand in `[+…]` and `[-…]`.
    private func summary(_ old: String, _ new: String) -> [String] {
        ChangeReview(from: old, to: new).blocks.map { block in
            let signs: [ChangeKind: String] = [.same: "=", .added: "+", .removed: "-", .changed: "~"]
            return (signs[block.kind] ?? "") + text(of: block)
        }
    }

    private func text(of block: ChangeReview.Block) -> String {
        func line(_ pieces: [InlinePiece]) -> String {
            pieces.map { piece in
                let text = String(piece.text.characters)
                guard block.kind == .changed, piece.kind != .same else { return text }
                return (piece.kind == .added ? "[+" : "[-") + text + "]"
            }.joined()
        }
        switch block.content {
        case .heading(let level, let pieces): return "h\(level) " + line(pieces)
        case .paragraph(let pieces), .quote(let pieces): return line(pieces)
        case .item(let marker, _, let pieces): return marker + " " + line(pieces)
        case .code(let lines):
            return "code " + lines.map { $0.kind == .same ? $0.text : "\($0.kind)" }.joined(separator: "/")
        case .table(let rows):
            return "table " + rows.map { row in row.cells.map(line).joined(separator: "|") }.joined(separator: "/")
        case .rule: return "rule"
        }
    }

    @Test func showsNewGoneAndChangedPassages() {
        let old = "# Title\n\nThe export writes CSV files.\n\n- One\n- Two\n\nThis goes away.\n"
        let new = "# Title\n\nThe export writes HTML and JSON files.\n\n- One\n- Two\n- Three\n"
        #expect(
            summary(old, new) == [
                "=h1 Title", "~The export writes [-CSV][+HTML and JSON] files.", "=• One", "=• Two", "+• Three",
                "-This goes away.",
            ]
                || summary(old, new) == [
                    "=h1 Title", "~The export writes [-CSV][+HTML and JSON] files.", "=• One", "=• Two",
                    "-This goes away.",
                    "+• Three",
                ])
    }

    @Test func ignoresEmptyLinesAndNewNumbers() {
        let review = ChangeReview(from: "a\n\n\n1. x\n2. y\n", to: "a\n\n3. x\n4. y")
        #expect(!review.hasChanges && review.blocks.count == 3)
    }

    /// The look counts too: a new bold word or a new target of a link is a change.
    @Test func seesANewLook() {
        #expect(summary("A plain word here", "A **plain** word here") == ["~A [-plain][+plain] word here"])
        #expect(summary("See [x](a.md) now", "See [x](b.md) now") == ["~See [-x][+x] now"])
    }

    @Test func comparesCodeByLineAndTablesByCell() {
        #expect(summary("```\na\nb\n```", "```\na\nc\n```") == ["~code ```/a/removed/added/```"])
        let old = "| A | B |\n|---|---|\n| one | 1 |\n| two | 2 |"
        #expect(
            summary(old, old.replacingOccurrences(of: "| 2 |", with: "| 3 |"))
                == ["~table A|B/one|1/two|[-2][+3]"])
    }

    @Test func splitsADocumentIntoPassages() {
        let text = "---\na: 1\n---\n# H #\ntext\nmore\n> q\n> r\n---\n- [x] done\n  next\n<p>\nx\n</p>\n\n~~~\n# no\n"
        let passages = MarkdownPassage.split(text)
        #expect(
            passages.map(\.kind) == [
                .code, .heading(1), .paragraph, .quote, .rule, .item(marker: "☑", level: 0), .code, .code,
            ])
        #expect(passages.map(\.text)[1...5] == ["H", "text\nmore", "q\nr", "", "done\nnext"])
        #expect(passages.map(\.line) == [0, 3, 4, 6, 8, 9, 11, 15])
    }

    @Test func closesLongPartsWithoutAChange() {
        let old = (1...20).map { $0 == 10 ? "# Middle" : "passage number \($0)" }.joined(separator: "\n\n")
        let blocks = ChangeReview(from: old, to: old + "\n\nnew end").blocks
        let rows = ChangeFold.rows(blocks, expanded: [])
        #expect(rows.count == 4 && rows.first == .fold(0..<18, title: "Middle"))
        #expect(ChangeFold.rows(blocks, expanded: [0]).count == 21)
        #expect(ChangeReview(from: old, to: old + "\n\nnew end").stops == [20])
    }

    /// Every word of both versions is on the page.
    @Test func losesNoText() throws {
        let file = RoundTripTests.repository.appending(path: "specs/ux.md")
        let new = try String(contentsOf: file, encoding: .utf8)
        var lines = new.components(separatedBy: "\n")
        for index in stride(from: 5, to: lines.count, by: 7) { lines[index] = String(lines[index].dropLast(9)) }
        lines.removeSubrange(20..<26)
        let old = lines.joined(separator: "\n")
        func words(_ kinds: Set<ChangeKind>) -> Int {
            ChangeReview(from: old, to: new).blocks.reduce(0) { sum, block in
                func count(_ pieces: [InlinePiece]) -> Int {
                    pieces.filter { kinds.contains($0.kind) }.reduce(0) {
                        $0 + String($1.text.characters).count { !$0.isWhitespace }
                    }
                }
                switch block.content {
                case .heading(_, let pieces), .paragraph(let pieces), .quote(let pieces), .item(_, _, let pieces):
                    return sum + count(pieces)
                case .code, .table, .rule: return sum
                }
            }
        }
        func page(_ text: String) -> Int {
            ChangeReview(from: text, to: text).blocks.reduce(0) { sum, block in
                switch block.content {
                case .heading(_, let pieces), .paragraph(let pieces), .quote(let pieces), .item(_, _, let pieces):
                    return sum + pieces.reduce(0) { $0 + String($1.text.characters).count { !$0.isWhitespace } }
                case .code, .table, .rule: return sum
                }
            }
        }
        #expect(words([.same, .added]) == page(new))
        #expect(words([.same, .removed]) == page(old))
    }
}

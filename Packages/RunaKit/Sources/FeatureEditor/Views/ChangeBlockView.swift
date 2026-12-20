import DesignSystem
import SwiftUI

extension ChangeKind {
    var color: Color {
        switch self {
        case .same: .clear
        case .added: RunaColor.gitAdded
        case .removed: RunaColor.gitDeleted
        case .changed: RunaColor.gitModified
        }
    }

    /// Colour is never the only sign.
    var symbol: String {
        switch self {
        case .same: ""
        case .added: "plus"
        case .removed: "minus"
        case .changed: "pencil"
        }
    }

    var name: LocalizedStringKey {
        switch self {
        case .same: "Not changed"
        case .added: "Added"
        case .removed: "Removed"
        case .changed: "Changed"
        }
    }
}

/// One passage of the page (pure).
struct ChangeBlockView: View {
    let block: ChangeReview.Block
    let fontSize: Double
    let isCurrent: Bool
    let edit: (() -> Void)?
    @State private var isHovered = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, block.kind == .same ? 4 : 8)
            .background { if block.kind != .same { tint } }
            .overlay(alignment: .topTrailing) {
                if isHovered, let edit {
                    Button("Edit Here", systemImage: "pencil", action: edit).controlSize(.small).padding(6)
                }
            }
            .opacity(block.kind == .same ? 0.75 : 1)
            .onHover { isHovered = $0 }
            .accessibilityElement(children: .combine)
            .accessibilityHint(block.kind == .same ? Text(verbatim: "") : Text(block.kind.name))
    }

    /// Strong at the edge and soft over the text, as in Sylvra.
    private var tint: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let color = block.kind.color
        return
            shape
            .fill(
                LinearGradient(
                    stops: [
                        .init(color: color.opacity(0.24), location: 0),
                        .init(color: color.opacity(0.1), location: 0.35),
                        .init(color: color.opacity(0.06), location: 1),
                    ], startPoint: .leading, endPoint: .trailing)
            )
            .overlay(alignment: .leading) {
                Capsule().fill(color).frame(width: 3).padding(.vertical, 4).shadow(color: color.opacity(0.7), radius: 4)
            }
            .overlay { shape.strokeBorder(color.opacity(isCurrent ? 0.8 : 0)) }
            .overlay(alignment: .topLeading) {
                Image(systemName: block.kind.symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(color)
                    .frame(width: 16, height: 16).offset(x: -20, y: 8)
            }
    }

    @ViewBuilder private var content: some View {
        switch block.content {
        case .heading(let level, let pieces):
            text(pieces, size: fontSize * [1.75, 1.45, 1.2, 1.05, 1, 1][min(level, 6) - 1], weight: .bold)
                .padding(.top, 6)
        case .paragraph(let pieces): text(pieces)
        case .item(let marker, let level, let pieces):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: marker).font(.system(size: fontSize)).foregroundStyle(.secondary).monospacedDigit()
                text(pieces)
            }
            .padding(.leading, 10 + CGFloat(level) * 18)
        case .quote(let pieces):
            text(pieces).foregroundStyle(.secondary).padding(.leading, 12)
                .overlay(alignment: .leading) { Capsule().fill(.separator).frame(width: 3) }
        case .code(let lines): code(lines)
        case .table(let rows): ChangeTableView(rows: rows, fontSize: fontSize)
        case .rule: Divider().padding(.vertical, 6)
        }
    }

    private func text(_ pieces: [InlinePiece], size: Double? = nil, weight: Font.Weight = .regular) -> some View {
        Text(ChangeText.attributed(pieces, in: block.kind))
            .font(.system(size: size ?? fontSize, weight: weight)).lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func code(_ lines: [ChangeReview.Line]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                let isMarked = block.kind == .changed && line.kind != .same
                Text(verbatim: line.text.isEmpty ? " " : line.text)
                    .font(.system(size: fontSize * 0.85, design: .monospaced))
                    .strikethrough(line.kind == .removed, color: line.kind.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8).padding(.vertical, 1)
                    .background(isMarked ? line.kind.color.opacity(0.22) : .clear)
            }
        }
        .padding(.vertical, 6)
        .background(RunaColor.surfaceElevated.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Words that are new or gone.
enum ChangeText {
    static func attributed(_ pieces: [InlinePiece], in block: ChangeKind) -> AttributedString {
        var result = AttributedString()
        for (index, piece) in pieces.enumerated() {
            // The old and the new word must not look like one.
            if index > 0, pieces[index - 1].kind == .removed, piece.kind == .added {
                result += AttributedString("\u{2009}")
            }
            result += styled(piece, in: block)
        }
        return result
    }

    private static func styled(_ piece: InlinePiece, in block: ChangeKind) -> AttributedString {
        var text = piece.text
        guard piece.kind != .same, let first = text.characters.firstIndex(where: { !$0.isWhitespace }),
            let last = text.characters.lastIndex(where: { !$0.isWhitespace })
        else { return text }
        let words = first..<text.characters.index(after: last)
        if piece.kind == .removed { text[words].strikethroughStyle = .init(pattern: .solid, color: piece.kind.color) }
        // In a passage that is new as a whole, the tint of the passage is enough.
        if block == .changed {
            text[words].backgroundColor = piece.kind.color.opacity(piece.kind == .added ? 0.34 : 0.2)
            if piece.kind == .removed { text[words].foregroundColor = piece.kind.color }
        }
        return text
    }
}

private struct ChangeTableView: View {
    let rows: [ChangeReview.Row]
    let fontSize: Double

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                GridRow {
                    ForEach(Array(row.cells.enumerated()), id: \.offset) { _, cell in
                        Text(ChangeText.attributed(cell, in: row.kind))
                            .font(.system(size: fontSize * 0.93, weight: index == 0 ? .semibold : .regular))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(row.kind.color.opacity(row.kind == .same ? 0 : 0.14))
                            .border(RunaColor.hairline, width: 0.5)
                    }
                }
            }
        }
    }
}

/// How many passages changed, in the header (pure).
struct CountPill: View {
    let number: Int
    let kind: ChangeKind

    var body: some View {
        if number > 0 {
            HStack(spacing: 4) {
                Image(systemName: kind.symbol).font(.system(size: 9, weight: .bold))
                Text(verbatim: "\(number)").monospacedDigit()
            }
            .font(.caption.weight(.semibold)).foregroundStyle(kind.color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(kind.color.opacity(0.15), in: Capsule())
            .help(Text(kind.name))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(kind.name)).accessibilityValue(Text(verbatim: "\(number)"))
        }
    }
}

/// A closed part without a change (pure).
struct FoldView: View {
    let count: Int
    let title: String?
    let open: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            line
            Button(action: open) {
                HStack(spacing: 6) {
                    Image(systemName: "ellipsis")
                    if let title { Text(verbatim: title).lineLimit(1) }
                    Text("\(count) passages").foregroundStyle(.secondary)
                }
                .font(.caption).padding(.horizontal, 10).padding(.vertical, 4)
                .background(RunaColor.brandTint.opacity(0.7), in: Capsule())
                .overlay { Capsule().strokeBorder(RunaColor.hairline) }
                .contentShape(Capsule())
            }
            .buttonStyle(.plain).help("Show the part without changes")
            line
        }
        .padding(.vertical, 8)
    }

    private var line: some View { Rectangle().fill(RunaColor.hairline).frame(height: 1) }
}

/// The whole document in a narrow bar. A click goes to the change (pure).
struct ChangeOverview: View {
    let blocks: [ChangeReview.Block]
    let select: (Int) -> Void

    private struct Mark: Identifiable {
        let id: Int
        let kind: ChangeKind
        let start: Double
        let length: Double
    }

    private var marks: [Mark] {
        let total = Double(max(1, blocks.reduce(0) { $0 + $1.weight }))
        var position = 0.0
        return blocks.compactMap { block in
            let length = Double(block.weight) / total
            defer { position += length }
            return block.kind == .same ? nil : Mark(id: block.id, kind: block.kind, start: position, length: length)
        }
    }

    var body: some View {
        let marks = marks
        GeometryReader { proxy in
            let height = proxy.size.height - 16
            ZStack(alignment: .top) {
                Capsule().fill(RunaColor.hairline.opacity(0.5)).frame(width: 6)
                ForEach(marks) { mark in
                    Capsule().fill(mark.kind.color).frame(width: 6, height: max(4, mark.length * height))
                        .offset(y: mark.start * height)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { point in
                let place = (point.y - 8) / max(1, height)
                let nearest = marks.min {
                    abs($0.start + $0.length / 2 - place) < abs($1.start + $1.length / 2 - place)
                }
                if let nearest { select(nearest.id) }
            }
        }
        .frame(width: 18)
        .background(RunaColor.surfaceSidebar)
        .help("All changes. Click to go to one.")
        .accessibilityHidden(true)
    }
}

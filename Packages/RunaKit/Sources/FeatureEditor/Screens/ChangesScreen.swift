import DesignSystem
import SwiftUI

/// Two versions of a document as one page with the changes in it (container).
public struct ChangesScreen: View {
    private let title: String
    private let subtitle: String
    private let before: String?
    private let after: String
    private let appearance: EditorAppearance
    private let edit: ((Int) -> Void)?
    private let close: () -> Void
    @State private var review: ChangeReview?
    @State private var expanded: Set<Int> = []
    @State private var stop: Int?

    private struct Key: Equatable {
        let before: String?
        let after: String
    }

    /// - Parameters:
    ///   - before: `nil` while it loads.
    ///   - edit: goes to a line (from 0) in the editor. `nil` if `after` is not the open text.
    public init(
        title: String, subtitle: String, before: String?, after: String, appearance: EditorAppearance,
        edit: ((Int) -> Void)? = nil, close: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.before = before
        self.after = after
        self.appearance = appearance
        self.edit = edit
        self.close = close
    }

    public var body: some View {
        ScrollViewReader { scroll in
            VStack(spacing: 0) {
                header(scroll)
                Divider()
                content(scroll)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RunaColor.surfacePrimary)
        .task(id: Key(before: before, after: after)) {
            guard let before else {
                review = nil
                return
            }
            let after = after
            let result = await Task.detached { ChangeReview(from: before, to: after) }.value
            guard !Task.isCancelled else { return }
            if review == nil { (expanded, stop) = ([], nil) }
            review = result
        }
    }

    // MARK: Header

    private func header(_ scroll: ScrollViewProxy) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title).font(.callout.weight(.semibold)).lineLimit(1)
                Text(verbatim: subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let review, review.hasChanges {
                CountPill(number: review.count(.added), kind: .added)
                CountPill(number: review.count(.changed), kind: .changed)
                CountPill(number: review.count(.removed), kind: .removed)
                ControlGroup {
                    Button("Previous Change", systemImage: "chevron.up") { move(-1, in: review, scroll) }
                        .keyboardShortcut(.upArrow, modifiers: [.option, .command]).help("Previous change (⌥⌘↑)")
                    Button("Next Change", systemImage: "chevron.down") { move(1, in: review, scroll) }
                        .keyboardShortcut(.downArrow, modifiers: [.option, .command]).help("Next change (⌥⌘↓)")
                }
                .labelStyle(.iconOnly).fixedSize()
            }
            Button("Done", action: close).keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(RunaColor.surfaceSidebar)
    }

    private func move(_ offset: Int, in review: ChangeReview, _ scroll: ScrollViewProxy) {
        let stops = review.stops
        guard !stops.isEmpty else { return }
        let current = stop.flatMap(stops.firstIndex(of:)) ?? (offset > 0 ? -1 : 0)
        let next = stops[(current + offset + stops.count) % stops.count]
        stop = next
        withAnimation(.easeInOut(duration: 0.2)) { scroll.scrollTo(next, anchor: .center) }
    }

    // MARK: Page

    @ViewBuilder private func content(_ scroll: ScrollViewProxy) -> some View {
        if let review, review.hasChanges {
            HStack(spacing: 0) {
                page(review)
                ChangeOverview(blocks: review.blocks) { id in
                    reveal(id, in: review)
                    stop = id
                    withAnimation(.easeInOut(duration: 0.2)) { scroll.scrollTo(id, anchor: .center) }
                }
            }
        } else if review != nil {
            ContentUnavailableView(
                "No changes", systemImage: "checkmark.circle",
                description: Text(
                    before == after ? "Both versions are the same." : "Only spaces or empty lines are different.")
            )
            // Without it, the page is centred and the header moves down.
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func page(_ review: ChangeReview) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 4) {
                ForEach(ChangeFold.rows(review.blocks, expanded: expanded)) { row in
                    switch row {
                    case .block(let block):
                        ChangeBlockView(
                            block: block, fontSize: appearance.fontSize, isCurrent: block.id == stop,
                            edit: block.kind == .same ? nil : edit.map { edit in { edit(block.line) } }
                        )
                        .id(block.id)
                    case .fold(let range, let title):
                        FoldView(count: range.count, title: title) {
                            withAnimation(.easeOut(duration: 0.2)) { _ = expanded.insert(range.lowerBound) }
                        }
                    }
                }
            }
            .frame(maxWidth: appearance.columnWidth)
            .padding(.horizontal, 28).padding(.vertical, 20)
            .frame(maxWidth: .infinity)
            .textSelection(.enabled)
        }
    }

    private func reveal(_ id: Int, in review: ChangeReview) {
        for case .fold(let range, _) in ChangeFold.rows(review.blocks, expanded: expanded) where range.contains(id) {
            expanded.insert(range.lowerBound)
        }
    }
}

/// Long parts without a change are closed.
enum ChangeFold {
    enum Row: Identifiable, Equatable {
        case block(ChangeReview.Block)
        /// `title`: the last heading in the closed part.
        case fold(Range<Int>, title: String?)

        var id: Int {
            switch self {
            case .block(let block): block.id
            case .fold(let range, _): -1 - range.lowerBound
            }
        }
    }

    static func rows(_ blocks: [ChangeReview.Block], expanded: Set<Int>, context: Int = 2) -> [Row] {
        var rows: [Row] = []
        var index = 0
        while index < blocks.count {
            guard blocks[index].kind == .same else {
                rows.append(.block(blocks[index]))
                index += 1
                continue
            }
            let end = blocks[index...].firstIndex { $0.kind != .same } ?? blocks.count
            let first = index == 0 ? 0 : index + context
            let last = end == blocks.count ? end : end - context
            if last - first > 2, !expanded.contains(first) {
                rows += blocks[index..<first].map(Row.block)
                rows.append(.fold(first..<last, title: heading(in: blocks[first..<last])))
                rows += blocks[last..<end].map(Row.block)
            } else {
                rows += blocks[index..<end].map(Row.block)
            }
            index = end
        }
        return rows
    }

    private static func heading(in blocks: ArraySlice<ChangeReview.Block>) -> String? {
        for block in blocks.reversed() {
            if case .heading(_, let pieces) = block.content {
                return pieces.map { String($0.text.characters) }.joined()
            }
        }
        return nil
    }
}

#Preview {
    ChangesScreen(
        title: "Changes since the last commit", subtitle: "export.md",
        before: "# Export\n\nThe export writes CSV and JSON files.\n\n- One\n- Two\n\nGone.",
        after:
            "# Export\n\nThe export writes **HTML** and JSON files.\n\n- One\n- Two\n- Three\n\n| A | B |\n|---|---|\n| 1 | 2 |",
        appearance: EditorAppearance(), edit: { _ in }, close: {}
    )
    .frame(width: 700, height: 500)
}

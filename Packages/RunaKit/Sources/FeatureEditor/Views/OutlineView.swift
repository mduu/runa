import DesignSystem
import SwiftUI

/// The headings of the open document as a tree, with the user's place (pure: the collapsed sections are view state).
public struct OutlineView: View {
    private let items: [OutlineItem]
    private let place: Int?
    private let select: (OutlineItem) -> Void
    @State private var collapsed: Set<String> = []

    /// - Parameter place: where the user is in the document, in UTF-16 units.
    public init(items: [OutlineItem], place: Int?, select: @escaping (OutlineItem) -> Void) {
        self.items = items
        self.place = place
        self.select = select
    }

    public var body: some View {
        if items.isEmpty {
            ContentUnavailableView(
                "No headings", systemImage: "list.bullet.indent",
                description: Text("Headings start with #. They show here as a tree."))
        } else {
            let tree = OutlineTree(items: items, place: place, collapsed: collapsed)
            VStack(spacing: 0) {
                header(tree)
                Divider()
                rows(tree)
            }
        }
    }

    private func header(_ tree: OutlineTree) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(verbatim: tree.title?.title ?? String(localized: "Headings"))
                    .font(.callout.weight(.semibold)).lineLimit(2)
                Spacer(minLength: 4)
                let parents = Set(tree.rows.filter { $0.depth == 0 && $0.descendants > 0 }.map(\.id))
                Button("Collapse All", systemImage: "rectangle.compress.vertical") { collapsed = parents }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Collapse all sections")
                    .disabled(parents.isEmpty || parents.isSubset(of: collapsed))
            }
            if !tree.path.isEmpty {
                Text(verbatim: tree.path.map(\.title).joined(separator: " › "))
                    .font(.caption).foregroundStyle(RunaColor.brandPrimary).lineLimit(2)
                    .accessibilityLabel(Text("You are in \(tree.path.map(\.title).joined(separator: ", "))"))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func rows(_ tree: OutlineTree) -> some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(tree.rows) { row in
                        OutlineRow(row: row, select: { select(row.item) }, toggle: { toggle(row.id) })
                            .id(row.id)
                    }
                }
                .padding(8)
            }
            .onChange(of: tree.rows.first(where: \.isCurrent)?.id) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.2)) { scroll.scrollTo(id, anchor: nil) }
            }
        }
    }

    private func toggle(_ id: String) {
        if collapsed.contains(id) { collapsed.remove(id) } else { collapsed.insert(id) }
    }
}

private struct OutlineRow: View {
    let row: OutlineTree.Row
    let select: () -> Void
    let toggle: () -> Void
    @State private var isHovered = false

    private var content: OutlineContent { row.item.content }
    private var isPart: Bool { row.depth == 0 && row.descendants > 0 }
    private var tasksAreDone: Bool { content.tasks > 0 && content.tasksDone == content.tasks }

    var body: some View {
        HStack(spacing: 6) {
            if row.descendants > 0 {
                Button(action: toggle) {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                        .rotationEffect(.degrees(row.isCollapsed ? 0 : 90))
                        .frame(width: 16, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(muted)
                .accessibilityLabel(row.isCollapsed ? "Expand \(row.item.title)" : "Collapse \(row.item.title)")
            } else {
                Color.clear.frame(width: 16, height: 1)
            }
            Button(action: select) {
                HStack(spacing: 8) {
                    icon.frame(width: 18)
                    Text(verbatim: row.item.title).lineLimit(1).truncationMode(.tail)
                        .fontWeight(row.isCurrent || row.isOnPath || isPart ? .semibold : .regular)
                        .foregroundStyle(titleStyle)
                    Spacer(minLength: 4)
                    if content.tasks > 0, !tasksAreDone {
                        Text(verbatim: "\(content.tasksDone)/\(content.tasks)").font(.caption.monospacedDigit())
                            .foregroundStyle(muted)
                            .help("\(content.tasksDone) of \(content.tasks) tasks done")
                    }
                    if row.isCollapsed {
                        Text(verbatim: "\(row.descendants)").font(.caption).foregroundStyle(muted)
                            .padding(.horizontal, 6)
                            .overlay(
                                Capsule().strokeBorder(row.isCurrent ? RunaColor.selectionDetail : RunaColor.hairline)
                            )
                            .help("\(row.descendants) headings in this section")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, CGFloat(row.depth) * 14 + 2).padding(.trailing, 8).frame(minHeight: 28)
        .background(background, in: RoundedRectangle(cornerRadius: 7))
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(row.isCurrent ? .isSelected : [])
    }

    @ViewBuilder private var icon: some View {
        let symbol: Symbol =
            if isPart {
                Symbol(name: "folder", color: RunaColor.brandPrimary, help: "A part with \(row.descendants) headings")
            } else if content.hasDiagram {
                Symbol(
                    name: "point.3.connected.trianglepath.dotted", color: RunaColor.outlineDiagram,
                    help: "Has a diagram")
            } else if content.hasTable {
                Symbol(name: "tablecells", color: RunaColor.outlineTable, help: "Has a table")
            } else if tasksAreDone {
                Symbol(name: "checkmark.circle", color: RunaColor.gitAdded, help: "All tasks done")
            } else if content.tasks > 0 {
                Symbol(name: "checklist", color: RunaColor.gitModified, help: "Has tasks")
            } else {
                Symbol(name: "text.alignleft", color: .secondary, help: "Text")
            }
        Image(systemName: symbol.name).font(.system(size: 12))
            .foregroundStyle(row.isCurrent ? RunaColor.selectionDetail : symbol.color)
            .help(symbol.help)
    }

    private struct Symbol {
        let name: String
        let color: Color
        let help: LocalizedStringKey
    }

    private var titleStyle: Color {
        if row.isCurrent { return RunaColor.selectionText }
        if row.isOnPath { return RunaColor.brandPrimary }
        return row.depth == 0 ? .primary : .primary.opacity(0.85)
    }

    private var muted: Color { row.isCurrent ? RunaColor.selectionDetail : .secondary }

    private var background: Color {
        if row.isCurrent { return RunaColor.selectionFill }
        return isHovered ? RunaColor.brandTint : .clear
    }
}

#Preview {
    let text = """
        # Offline queue — runbook
        ## Part 1 — Overview
        ### Overview diagram
        ```mermaid
        graph TD; A-->B
        ```
        ### Phases
        | Phase | Goal |
        |---|---|
        ### Gates
        - [x] One
        - [ ] Two
        ## Part 2 — Detailed runbook
        ### P0 — Agreements
        - [x] Signed
        ### P1 — Old system ready
        """
    OutlineView(items: Outline.items(in: text), place: (text as NSString).range(of: "Phases").location) { _ in }
        .frame(width: 300, height: 420)
}

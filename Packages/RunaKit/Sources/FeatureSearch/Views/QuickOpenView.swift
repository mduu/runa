import DesignSystem
import SwiftUI

/// A file or a command in ⌘K.
public struct QuickOpenItem: Identifiable {
    public let id: String
    public let title: String
    public let detail: String
    public let symbol: String
    /// What the query is compared with besides the title.
    let path: String
    let isCommand: Bool
    let run: () -> Void

    public static func file(
        id: String, name: String, path: String, location: String, open: @escaping () -> Void
    ) -> QuickOpenItem {
        QuickOpenItem(
            id: id, title: name, detail: location + " › " + path, symbol: "doc.text", path: location + "/" + path,
            isCommand: false, run: open)
    }

    public static func command(_ title: String, symbol: String, run: @escaping () -> Void) -> QuickOpenItem {
        QuickOpenItem(
            id: "command:" + title, title: title, detail: "", symbol: symbol, path: title, isCommand: true, run: run)
    }
}

enum QuickOpenFilter {
    /// Without a query: the recent files, then the commands. With one: the best files, then the commands.
    static func items(_ all: [QuickOpenItem], recent: [String], query: String, limit: Int = 50) -> [QuickOpenItem] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            let files = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            return recent.prefix(12).compactMap { files[$0] } + all.filter(\.isCommand)
        }
        let rank = Dictionary(recent.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return
            all.compactMap { item -> (item: QuickOpenItem, score: Int)? in
                guard var score = FuzzyMatcher.score(query, name: item.title, path: item.path) else { return nil }
                if let position = rank[item.id] { score += max(0, 12 - position) }
                return (item, score)
            }
            .sorted { lhs, rhs in
                if lhs.item.isCommand != rhs.item.isCommand { return rhs.item.isCommand }
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.item.path < rhs.item.path
            }
            .prefix(limit).map(\.item)
    }
}

/// The ⌘K palette (container for the query and the selection).
public struct QuickOpenView: View {
    private let items: [QuickOpenItem]
    private let recent: [String]
    private let prompt: LocalizedStringKey
    private let close: () -> Void
    @State private var query = ""
    @State private var selection = 0
    @FocusState private var isFocused: Bool

    public init(
        items: [QuickOpenItem], recent: [String], prompt: LocalizedStringKey = "Open a file or run a command",
        close: @escaping () -> Void
    ) {
        self.prompt = prompt
        self.items = items
        self.recent = recent
        self.close = close
    }

    public var body: some View {
        let shown = QuickOpenFilter.items(items, recent: recent, query: query)
        VStack(spacing: 0) {
            TextField(prompt, text: $query)
                .textFieldStyle(.plain)
                .font(.title3)
                .padding(14)
                .focused($isFocused)
                .onSubmit { run(shown) }
                .onKeyPress(.downArrow) { move(1, in: shown) }
                .onKeyPress(.upArrow) { move(-1, in: shown) }
                .onKeyPress(.escape) {
                    close()
                    return .handled
                }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                            row(item, isSelected: index == selection)
                                .id(item.id)
                                .onTapGesture {
                                    selection = index
                                    run(shown)
                                }
                        }
                    }
                    .padding(6)
                }
                .onChange(of: selection) { _, index in
                    if shown.indices.contains(index) { proxy.scrollTo(shown[index].id) }
                }
            }
            .frame(maxHeight: 360)
            .fixedSize(horizontal: false, vertical: shown.count < 8)
        }
        .frame(width: 620)
        .floatingPanel()
        .onAppear { isFocused = true }
        .onChange(of: query) { selection = 0 }
    }

    private func row(_ item: QuickOpenItem, isSelected: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: item.symbol)
                .foregroundStyle(isSelected ? RunaColor.selectionDetail : .secondary).frame(width: 18)
            Text(item.title).lineLimit(1)
                .foregroundStyle(isSelected ? RunaColor.selectionText : .primary)
            Text(item.detail).lineLimit(1).truncationMode(.middle)
                .foregroundStyle(isSelected ? RunaColor.selectionDetail : .secondary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(isSelected ? RunaColor.selectionFill : .clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func move(_ offset: Int, in shown: [QuickOpenItem]) -> KeyPress.Result {
        guard !shown.isEmpty else { return .handled }
        selection = min(max(0, selection + offset), shown.count - 1)
        return .handled
    }

    private func run(_ shown: [QuickOpenItem]) {
        guard shown.indices.contains(selection) else { return }
        close()
        shown[selection].run()
    }
}

#Preview {
    QuickOpenView(
        items: [
            .file(id: "1", name: "ux.md", path: "specs/ux.md", location: "runa", open: {}),
            .command("Add Folder…", symbol: "folder.badge.plus", run: {}),
        ], recent: ["1"], close: {}
    ).padding(40)
}

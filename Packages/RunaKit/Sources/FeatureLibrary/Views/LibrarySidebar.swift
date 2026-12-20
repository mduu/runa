import AppKit
import DesignSystem
import RunaCore
import SwiftUI

/// What the sidebar asks the app to do.
public struct LibraryActions {
    public var open: (DocumentID) -> Void
    public var makeCurrent: (Worktree, LibraryFolder) -> Void
    public var newWorktree: (LibraryFolder) -> Void
    public var removeWorktree: (Worktree, LibraryFolder) -> Void
    public var addFolder: () -> Void
    public var newFile: (_ root: URL, _ directory: String) -> Void
    public var rename: (DocumentID) -> Void
    public var trash: (DocumentID) -> Void
    public var openTerminal: (URL) -> Void
    public var openClaude: (URL) -> Void

    public init(
        open: @escaping (DocumentID) -> Void, makeCurrent: @escaping (Worktree, LibraryFolder) -> Void,
        newWorktree: @escaping (LibraryFolder) -> Void,
        removeWorktree: @escaping (Worktree, LibraryFolder) -> Void, addFolder: @escaping () -> Void,
        newFile: @escaping (URL, String) -> Void, rename: @escaping (DocumentID) -> Void,
        trash: @escaping (DocumentID) -> Void, openTerminal: @escaping (URL) -> Void,
        openClaude: @escaping (URL) -> Void
    ) {
        self.open = open
        self.makeCurrent = makeCurrent
        self.newWorktree = newWorktree
        self.removeWorktree = removeWorktree
        self.addFolder = addFolder
        self.newFile = newFile
        self.rename = rename
        self.trash = trash
        self.openTerminal = openTerminal
        self.openClaude = openClaude
    }
}

/// The library: repositories, worktrees and Markdown files (container).
public struct LibrarySidebar: View {
    @Bindable private var model: LibraryModel
    private let openDocument: DocumentID?
    private let marks: [String: WorktreeMark]
    private let actions: LibraryActions
    @State private var selection: String?

    public init(
        model: LibraryModel, openDocument: DocumentID?, marks: [String: WorktreeMark], actions: LibraryActions
    ) {
        self.marks = marks
        self.model = model
        self.openDocument = openDocument
        self.actions = actions
    }

    public var body: some View {
        let rows = model.rows
        List(selection: $selection) {
            ForEach(rows) { row in
                SidebarRowView(row: row, mark: mark(of: row), toggle: { toggle(row) })
                    .contextMenu { menu(for: row) }
            }
        }
        .listStyle(.sidebar)
        .onChange(of: selection) { _, id in
            guard let row = rows.first(where: { $0.id == id }) else { return }
            select(row)
        }
        .onChange(of: openDocument, initial: true) { _, document in
            selection = document.map { SidebarRow.id(root: $0.root, path: $0.path) }
        }
        .onKeyPress(.rightArrow) { setSelectedExpanded(true) }
        .onKeyPress(.leftArrow) { setSelectedExpanded(false) }
        .onKeyPress(.return) {
            guard let document = rows.first(where: { $0.id == selection })?.document else { return .ignored }
            actions.rename(document)
            return .handled
        }
        .safeAreaInset(edge: .bottom) { footer }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button(action: actions.addFolder) { Image(systemName: "plus") }
                .buttonStyle(.borderless)
                .help("Add Folder… (⇧⌘O)")
                .accessibilityLabel("Add folder")
            TextField("Filter", text: $model.filter)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
        }
        .padding(10)
    }

    private func mark(of row: SidebarRow) -> WorktreeMark? {
        if case .worktree(_, let worktree, _, _) = row.kind { return marks[worktree.url.path] }
        return nil
    }

    private func select(_ row: SidebarRow) {
        switch row.kind {
        case .file(let document, _):
            if document != openDocument { actions.open(document) }
        case .worktree(let folder, let worktree, let isCurrent, _):
            if !isCurrent { actions.makeCurrent(worktree, folder) }
        default: break
        }
    }

    private func toggle(_ row: SidebarRow) {
        guard let isExpanded = row.isExpanded else { return }
        withAnimation(.easeOut(duration: 0.15)) { model.setExpanded(row, !isExpanded) }
    }

    private func setSelectedExpanded(_ isExpanded: Bool) -> KeyPress.Result {
        guard let row = model.rows.first(where: { $0.id == selection }), let current = row.isExpanded,
            current != isExpanded
        else { return .ignored }
        toggle(row)
        return .handled
    }

    @ViewBuilder private func menu(for row: SidebarRow) -> some View {
        switch row.kind {
        case .repository(let folder, let isMissing, _):
            if !isMissing {
                rootItems(model.currentRoot(of: folder))
                if model.currentWorktree(of: folder) != nil {
                    Button("New Worktree…") { actions.newWorktree(folder) }
                }
            }
            Divider()
            Button("Move Up") { model.move(folder, by: -1) }
            Button("Move Down") { model.move(folder, by: 1) }
            Button("Remove from Runa") { model.remove(folder) }
        case .worktree(let folder, let worktree, let isCurrent, _):
            Button("Make Current") { actions.makeCurrent(worktree, folder) }.disabled(isCurrent)
            rootItems(worktree.url)
            if !worktree.isMain {
                Divider()
                Button("Remove Worktree…") { actions.removeWorktree(worktree, folder) }
            }
        case .directory(let root, let path, _, _):
            Button("New File…") { actions.newFile(root, path) }
            Button("Reveal in Finder") { reveal(root.appending(path: path)) }
        case .file(let document, _):
            Button("Rename…") { actions.rename(document) }
            Button("Move to Trash") { actions.trash(document) }
            Divider()
            Button("Reveal in Finder") { reveal(document.url) }
            Button("Copy Relative Path") { copy(document.path) }
            Button("Copy as @Path") { copy("@" + document.path) }
            Button("Copy Absolute Path") { copy(document.url.path) }
            Button("Open in Terminal") { actions.openTerminal(document.root) }
        case .empty(let root):
            Button("New File…") { actions.newFile(root, "") }
        }
    }

    @ViewBuilder private func rootItems(_ root: URL) -> some View {
        Button("New File…") { actions.newFile(root, "") }
        Button("New Terminal Tab Here") { actions.openTerminal(root) }
        Button("Open in Claude Code") { actions.openClaude(root) }
        Button("Reveal in Finder") { reveal(root) }
    }

    private func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

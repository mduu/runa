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
    public var move: (_ document: DocumentID, _ directory: String) -> Void
    /// Files that the user dropped on a row, but that do not lie in its working copy.
    public var openDropped: ([URL]) -> Void
    public var trash: (DocumentID) -> Void
    public var openTerminal: (URL) -> Void
    public var openClaude: (URL) -> Void

    public init(
        open: @escaping (DocumentID) -> Void, makeCurrent: @escaping (Worktree, LibraryFolder) -> Void,
        newWorktree: @escaping (LibraryFolder) -> Void,
        removeWorktree: @escaping (Worktree, LibraryFolder) -> Void, addFolder: @escaping () -> Void,
        newFile: @escaping (URL, String) -> Void, rename: @escaping (DocumentID) -> Void,
        move: @escaping (DocumentID, String) -> Void, openDropped: @escaping ([URL]) -> Void,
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
        self.move = move
        self.openDropped = openDropped
        self.trash = trash
        self.openTerminal = openTerminal
        self.openClaude = openClaude
    }
}

/// The library: repositories, worktrees and Markdown files (container).
public struct LibrarySidebar<RepositoryItems: View>: View {
    @Bindable private var model: LibraryModel
    private let openDocument: DocumentID?
    private let marks: [String: WorktreeMark]
    private let isByClaude: (DocumentID) -> Bool
    private let actions: LibraryActions
    /// Menu items of the app for a repository.
    private let repositoryItems: (LibraryFolder) -> RepositoryItems
    @State private var selection: String?
    @FocusState private var focus: Area?

    private enum Area { case filter, list }

    private var isFilterFocused: Bool { focus == .filter }

    public init(
        model: LibraryModel, openDocument: DocumentID?, marks: [String: WorktreeMark],
        isByClaude: @escaping (DocumentID) -> Bool = { _ in false }, actions: LibraryActions,
        @ViewBuilder repositoryItems: @escaping (LibraryFolder) -> RepositoryItems
    ) {
        self.marks = marks
        self.isByClaude = isByClaude
        self.model = model
        self.openDocument = openDocument
        self.actions = actions
        self.repositoryItems = repositoryItems
    }

    public var body: some View {
        let rows = model.rows
        List(selection: $selection) {
            ForEach(rows) { row in
                SidebarRowView(
                    row: row, mark: mark(of: row), isByClaude: row.document.map(isByClaude) ?? false,
                    toggle: { toggle(row) }
                )
                .contextMenu { menu(for: row) }
                .modifier(FileDrag(dragged: dragged(row), place: place(of: row), drop: drop))
            }
        }
        .focused($focus, equals: .list)
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(RunaColor.surfaceSidebar)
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
        .safeAreaInset(edge: .top, spacing: 0) { filterField }
        // Not the filter: the arrow keys work in the list at once.
        .task { focus = .list }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
    }

    private var filterField: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal.decrease").foregroundStyle(.secondary)
            TextField("Filter files", text: $model.filter).textFieldStyle(.plain)
                .focused($focus, equals: .filter)
                .onExitCommand { model.filter = "" }
            if !model.filter.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { model.filter = "" }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(RunaColor.surfaceElevated, in: shape)
        .overlay {
            shape.strokeBorder(isFilterFocused ? RunaColor.brandPrimary.opacity(0.6) : RunaColor.hairline)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RunaColor.surfaceSidebar)
    }

    private var footer: some View {
        HStack {
            Button(action: actions.addFolder) { Label("Add Folder…", systemImage: "plus") }
                .buttonStyle(.borderless)
                .help("Add Folder… (⇧⌘O)")
            Spacer()
            if model.folders.count > 1 {
                Menu("Sort Folders", systemImage: "arrow.up.arrow.down") { sortPicker.pickerStyle(.inline) }
                    .labelStyle(.iconOnly).menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .help("Sort the folders")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RunaColor.surfaceSidebar)
    }

    private var sortPicker: some View {
        Picker("Sort Folders", selection: Binding(get: { model.sortsByName }, set: { model.setSortsByName($0) })) {
            Text("By Name").tag(true)
            Text("My Own Order").tag(false)
        }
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
                    repositoryItems(folder)
                }
            }
            Divider()
            sortPicker
            Button("Move Up") { model.move(folder, by: -1) }.disabled(folder.id == model.folders.first?.id)
            Button("Move Down") { model.move(folder, by: 1) }.disabled(folder.id == model.folders.last?.id)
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
            moveMenu(for: document)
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

    private func moveMenu(for document: DocumentID) -> some View {
        Menu("Move to") {
            let current = (document.path as NSString).deletingLastPathComponent
            ForEach([""] + (model.roots[document.root.path]?.directories ?? []), id: \.self) { directory in
                Button(directory.isEmpty ? document.root.lastPathComponent : directory) {
                    actions.move(document, directory)
                }
                .disabled(directory == current)
            }
        }
    }

    private func dragged(_ row: SidebarRow) -> URL? {
        if case .repository(let folder, _, _) = row.kind { return folder.url }
        return row.document?.url
    }

    /// Where a file goes that the user drops on the row.
    private func place(of row: SidebarRow) -> DocumentID? {
        switch row.kind {
        case .repository(let folder, let isMissing, _):
            isMissing ? nil : DocumentID(root: model.currentRoot(of: folder), path: "")
        case .worktree(_, let worktree, _, _): DocumentID(root: worktree.url, path: "")
        case .directory(let root, let path, _, _): DocumentID(root: root, path: path)
        case .file, .empty: nil
        }
    }

    /// Moves files inside their working copy, and a folder of the library to the place of another one. Everything else opens as if it was dropped on the window.
    private func drop(_ urls: [URL], on place: DocumentID) -> Bool {
        if urls.count == 1, let folder = model.folders.first(where: { $0.url.path == urls[0].path }) {
            guard let target = model.location(of: place.root)?.folder else { return false }
            withAnimation(.easeOut(duration: 0.15)) { model.move(folder, to: target) }
            return true
        }
        let documents = urls.map { model.document(at: $0) }
        guard documents.allSatisfy({ $0?.root.path == place.root.path }) else {
            // A file of a different working copy stays where it is.
            guard documents.allSatisfy({ $0 == nil }) else { return false }
            actions.openDropped(urls)
            return true
        }
        for document in documents.compactMap(\.self) { actions.move(document, place.path) }
        return true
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

/// Files and the folders of the library can be dragged. Folders take them.
private struct FileDrag: ViewModifier {
    let dragged: URL?
    let place: DocumentID?
    let drop: ([URL], DocumentID) -> Bool
    @State private var isTarget = false

    func body(content: Content) -> some View {
        if let place {
            let target =
                content
                .background(isTarget ? RunaColor.brandTint : .clear, in: RoundedRectangle(cornerRadius: 5))
                .dropDestination(for: URL.self) { urls, _ in
                    drop(urls, place)
                } isTargeted: {
                    isTarget = $0
                }
            if let dragged { target.draggable(dragged) } else { target }
        } else if let dragged {
            content.draggable(dragged)
        } else {
            content
        }
    }
}

import DesignSystem
import FeatureDiagrams
import FeatureEditor
import FeatureGit
import FeatureLibrary
import FeatureSearch
import FeatureTerminal
import RunaCore
import SwiftUI

/// The main window: library, document, terminal and inspector.
struct RootScreen: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.columnWidth) private var columnWidth = AppSettings.defaultColumnWidth
    @AppStorage("terminal.height") private var terminalHeight = 260.0

    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 200, ideal: 280, max: 480)
        } detail: {
            VStack(spacing: 0) {
                documentArea.frame(maxWidth: .infinity, maxHeight: .infinity)
                if model.terminal.isPresented {
                    TerminalDivider(height: $terminalHeight)
                    TerminalPanel(model: model.terminal).frame(height: terminalHeight)
                }
            }
            .frame(minWidth: 420)
        }
        .inspector(isPresented: $model.isInspectorPresented) {
            OutlineView(items: Outline.items(in: model.document.text)) { model.document.scroll(to: $0.range) }
                .inspectorColumnWidth(min: 180, ideal: 240, max: 400)
        }
        .navigationTitle(model.document.document?.name ?? "Runa")
        .navigationSubtitle(model.locationTitle)
        .toolbar { RootToolbar(model: model) }
        .overlay(alignment: .top) { quickOpen }
        .dropDestination(for: URL.self) { urls, _ in
            Task { for url in urls { await model.open(url) } }
            return true
        }
        .sheet(item: $model.commitRoot) { CommitSheet(root: $0.url, model: model.git) }
        .sheet(item: $model.fileRequest) { request in
            FileNameSheet(request: request) { name in await model.finish(request, name: name) }
        }
        .alert("Runa", isPresented: presence($model.errorMessage)) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .alert("Git", isPresented: presence(Bindable(model.git).errorMessage)) {
            Button("OK") {}
            Button("Open in Terminal") { if let root = model.currentRoot { model.terminal.openTab(directory: root) } }
        } message: {
            Text(model.git.errorMessage ?? "")
        }
        .confirmationDialog(
            "There are uncommitted changes", isPresented: presence(Bindable(model.git).pullNeedsDecision),
            presenting: model.git.pullNeedsDecision
        ) { root in
            Button("Commit…") { model.commitRoot = .init(url: root) }
            Button("Pull with Autostash") { Task { await model.git.pull(root, autostash: true) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Git cannot rebase with uncommitted changes. Autostash puts them aside and applies them again.")
        }
    }

    @ViewBuilder private var sidebar: some View {
        if model.search.isPresented {
            SearchSidebar(model: model.search) { model.open($0) }
        } else {
            LibrarySidebar(
                model: model.library, openDocument: model.document.document,
                actions: LibraryActions(
                    open: { id in Task { await model.show(id) } },
                    makeCurrent: { model.switchWorktree($0, in: $1) },
                    addFolder: { model.chooseFolder() },
                    newFile: { model.fileRequest = .create(root: $0, directory: $1) },
                    rename: { model.fileRequest = .rename($0) }, trash: { model.moveToTrash($0) },
                    openTerminal: { model.terminal.openTab(title: $0.lastPathComponent, directory: $0) },
                    openClaude: { model.terminal.openClaude(in: $0) }))
        }
    }

    @ViewBuilder private var documentArea: some View {
        if let document = model.document.document {
            VStack(spacing: 0) {
                BreadcrumbBar(model: model, document: document)
                Divider()
                if model.currentStatus?.operation != nil { operationBanner(document.root) }
                DocumentScreen(
                    model: model.document,
                    appearance: EditorAppearance(fontSize: fontSize, columnWidth: columnWidth),
                    openLink: { model.openLink($0) }, blockOverlay: diagram)
            }
        } else if model.library.folders.isEmpty {
            ContentUnavailableView {
                Label("Read and edit the Markdown of your repositories", systemImage: "doc.text.magnifyingglass")
            } description: {
                Text("Add a git repository or a folder. You can also drop it on this window.")
            } actions: {
                Button("Add Folder…") { model.chooseFolder() }.buttonStyle(.borderedProminent)
            }
        } else {
            ContentUnavailableView(
                "No document", systemImage: "doc.text", description: Text("Press ⌘K to open a file."))
        }
    }

    @ViewBuilder private func diagram(over block: CodeBlock) -> some View {
        if block.language.lowercased() == "mermaid" {
            DiagramBlockView(
                source: block.code, renderer: model.diagrams,
                zoom: { openWindow(id: RunaApp.diagramWindow, value: block.code) }, edit: block.edit)
        }
    }

    private func operationBanner(_ root: URL) -> some View {
        let isRebase = model.currentStatus?.operation == .rebase
        return BannerView(
            symbol: "exclamationmark.triangle",
            message: isRebase ? "A rebase is in progress." : "A merge is in progress."
        ) {
            if isRebase { Button("Abort Rebase") { Task { await model.git.abortRebase(root) } } }
            Button("Open in Terminal") { model.terminal.openTab(directory: root) }
        }
    }

    @ViewBuilder private var quickOpen: some View {
        if model.isQuickOpenPresented {
            ZStack(alignment: .top) {
                Color.black.opacity(0.001).onTapGesture { model.isQuickOpenPresented = false }
                QuickOpenView(items: model.quickOpenItems, recent: model.recent.map(\.url.path)) {
                    model.isQuickOpenPresented = false
                }
                .padding(.top, 60)
            }
        }
    }

    private func presence<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}

/// Where the document is: repository, worktree and path. The worktree part is the switcher.
private struct BreadcrumbBar: View {
    let model: AppModel
    let document: DocumentID

    var body: some View {
        HStack(spacing: 6) {
            if let place = model.library.location(of: document.root) {
                Text(place.folder.name).fontWeight(.medium)
                if let worktree = place.worktree {
                    separator
                    Menu {
                        ForEach(model.library.worktrees[place.folder.id]?.filter { !$0.isStale } ?? []) { other in
                            Button(other.displayName, systemImage: other.id == worktree.id ? "checkmark" : "") {
                                model.switchWorktree(other, in: place.folder)
                            }
                            .disabled(other.id == worktree.id)
                        }
                    } label: {
                        Label(worktree.displayName, systemImage: "arrow.triangle.branch")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Switch the worktree")
                }
                separator
            }
            Text(document.path).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            Spacer(minLength: 8)
            if model.document.isLocked { Label("Locked", systemImage: "lock.fill").foregroundStyle(.secondary) }
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    private var separator: some View {
        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
    }
}

/// The line above the terminal: drag it to change the height.
private struct TerminalDivider: View {
    @Binding var height: Double
    @State private var start: Double?

    var body: some View {
        Divider()
            .overlay(Color.clear.frame(height: 9).contentShape(Rectangle()))
            .pointerStyle(.frameResize(position: .top))
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let begin = start ?? height
                        start = begin
                        height = min(max(120, begin - value.translation.height), 700)
                    }
                    .onEnded { _ in start = nil })
    }
}

/// Asks for a file name.
private struct FileNameSheet: View {
    let request: AppModel.FileRequest
    let finish: (String) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch request {
            case .create(let root, let directory):
                Text("New File").font(.headline)
                Text(verbatim: directory.isEmpty ? root.lastPathComponent : root.lastPathComponent + "/" + directory)
                    .foregroundStyle(.secondary)
            case .rename(let document):
                Text("Rename").font(.headline)
                Text(document.path).foregroundStyle(.secondary)
            }
            TextField("Name", text: $name).onSubmit(submit)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("OK", action: submit).keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear { if case .rename(let document) = request { name = document.name } }
    }

    private func submit() {
        let name = name
        dismiss()
        Task { await finish(name) }
    }
}

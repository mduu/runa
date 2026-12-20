import DesignSystem
import FeatureDiagrams
import FeatureEditor
import FeatureGit
import FeatureLibrary
import FeatureSearch
import FeatureTerminal
import FeatureUpdates
import FeatureWorktrees
import RunaCore
import SwiftUI

/// The main window: library, document, terminal and inspector.
struct RootScreen: View {
    @Bindable var model: AppModel
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.columnWidth) private var columnWidth = AppSettings.defaultColumnWidth
    @AppStorage("terminal.height") private var terminalHeight = 360.0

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
            InspectorPanel(model: model) { ClaudeInspector(model: model) }.inspectorColumnWidth(
                min: 220, ideal: 300, max: 520)
        }
        .containerBackground(RunaColor.surfacePrimary, for: .window)
        .toolbarBackground(RunaColor.surfacePrimary, for: .windowToolbar)
        .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
        .navigationTitle(model.document.document?.name ?? "Runa")
        .toolbar { RootToolbar(model: model) }
        .overlay(alignment: .topTrailing) { UpdatePanel(model: model.updates) }
        .overlay(alignment: .top) { quickOpen }
        .dropDestination(for: URL.self) { urls, _ in
            Task { for url in urls { await model.open(url) } }
            return true
        }
        .sheet(item: $model.commitRoot) { request in
            CommitSheet(
                root: request.url, model: model.git, only: request.only,
                draft: model.chat.isInstalled ? { try await model.commitDraft(for: $0) } : nil)
        }
        .sheet(item: $model.fileRequest) { request in
            FileNameSheet(request: request) { name in await model.finish(request, name: name) }
        }
        .modifier(WorktreeSheets(model: model))
        .task { await model.showLastDocument() }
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
        .modifier(PushQuestion(model: model))
        .modifier(ProtectedQuestions(model: model))
        .task(id: model.chatRepository) { await model.loadDefaultBranch() }
        .confirmationDialog(
            "There are uncommitted changes", isPresented: presence(Bindable(model.git).pullNeedsDecision),
            presenting: model.git.pullNeedsDecision
        ) { root in
            Button("Commit…") { model.requestCommit(.init(url: root)) }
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
                model: model.library, openDocument: model.document.document, marks: model.worktrees.marks,
                isByClaude: { model.chat.isMarked($0.path, in: $0.root) },
                actions: LibraryActions(
                    open: { id in Task { await model.show(id) } },
                    makeCurrent: { model.switchWorktree($0, in: $1) },
                    newWorktree: { model.requestNewWorktree(in: $0) },
                    removeWorktree: { model.requestRemoval(of: $0, in: $1) },
                    addFolder: { model.chooseFolder() },
                    newFile: { model.fileRequest = .create(root: $0, directory: $1) },
                    rename: { model.fileRequest = .rename($0) }, move: { model.move($0, to: $1) },
                    openDropped: { urls in Task { for url in urls { await model.open(url) } } },
                    trash: { model.moveToTrash($0) },
                    openTerminal: { model.terminal.openTab(title: $0.lastPathComponent, directory: $0) },
                    openClaude: { model.terminal.openClaude(in: $0) }),
                repositoryItems: { folder in
                    Picker("Where Changes Go", selection: model.changePreference(of: folder.url)) {
                        ChangeTargetOptions()
                    }
                    Picker("Direct Changes on the Default Branch", selection: model.mainRule(of: folder.url)) {
                        MainBranchRuleOptions()
                    }
                })
        }
    }

    @ViewBuilder private var documentArea: some View {
        if let document = model.document.document {
            VStack(spacing: 0) {
                BreadcrumbBar(model: model, document: document)
                Divider()
                WorktreeBar(model: model)
                FinishedWorktreesBar(model: model.worktrees)
                if model.currentStatus?.operation != nil { operationBanner(document.root) }
                ClaudeChangeBar(model: model, document: document)
                DocumentScreen(
                    model: model.document,
                    appearance: EditorAppearance(fontSize: fontSize, columnWidth: columnWidth),
                    openLink: { model.openLink($0) },
                    askClaude: model.chat.isInstalled ? { model.askClaude() } : nil,
                    blockOverlay: { DiagramOverlay(block: $0, renderer: model.diagrams) }
                )
                .modifier(
                    ChangesOverlay(
                        model: model, appearance: EditorAppearance(fontSize: fontSize, columnWidth: columnWidth)))
            }
            .modifier(ClaudeOverlays(model: model))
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
            palette($model.isQuickOpenPresented) { close in
                QuickOpenView(items: model.quickOpenItems, recent: model.recent.map(\.url.path), close: close)
            }
        } else if model.isWorktreePickerPresented {
            palette($model.isWorktreePickerPresented) { close in
                QuickOpenView(items: model.worktreeItems, recent: [], prompt: "Switch to a worktree", close: close)
            }
        }
    }

    private func palette(
        _ isPresented: Binding<Bool>, @ViewBuilder content: (@escaping () -> Void) -> some View
    ) -> some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.001).onTapGesture { isPresented.wrappedValue = false }
            content { isPresented.wrappedValue = false }.padding(.top, 60)
        }
    }

    private func presence<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}

/// Before a push that leaves changes behind.
private struct PushQuestion: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        content.confirmationDialog(
            "Your changes are not committed",
            isPresented: Binding(
                get: { model.git.pushNeedsDecision != nil }, set: { if !$0 { model.git.pushNeedsDecision = nil } }),
            presenting: model.git.pushNeedsDecision
        ) { decision in
            Button("Commit and Push…") { model.requestCommit(.init(url: decision.root)) }
            Button(decision.isEmptyBranch ? "Publish the Empty Branch" : "Push Without Them") {
                Task { await model.git.push(decision.root, isDecided: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { decision in
            if decision.isEmptyBranch {
                Text("This branch has no commits yet. A push publishes the branch, but none of your changes.")
            } else {
                Text(
                    "A push takes only commits. These files stay behind: \(decision.files.formatted(.list(type: .and)))"
                )
            }
        }
    }
}

/// The line above the terminal: drag it to change the height.
struct TerminalDivider: View {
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
            if case .create = request {
                Text("For a new folder, write it in front: `folder/name`.").font(.callout).foregroundStyle(.secondary)
            }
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

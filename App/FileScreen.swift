import DesignSystem
import FeatureClaude
import FeatureDiagrams
import FeatureEditor
import FeatureTerminal
import RunaCore
import SwiftUI

/// The window of one file outside the user's folders: the document, and Claude and a terminal at its place.
struct FileScreen: View {
    @Bindable var model: FileWindowModel
    let app: AppModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.columnWidth) private var columnWidth = AppSettings.defaultColumnWidth
    /// The layout of the panels for the connected screens.
    private let displays = DisplaySetupMonitor.shared

    var body: some View {
        VStack(spacing: 0) {
            document.frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.terminal.isPresented {
                TerminalDivider(
                    height: Binding(get: { displays.terminalHeight }, set: { displays.setTerminalHeight($0) }))
                TerminalPanel(model: model.terminal).frame(height: displays.terminalHeight)
            }
        }
        .frame(minWidth: 420, minHeight: 320)
        .inspector(isPresented: $model.isInspectorPresented) {
            InspectorPanel(model: model) { FileClaudeInspector(model: model) }.rememberedColumn(.inspector)
        }
        .id(displays.setup)
        .containerBackground(RunaColor.surfacePrimary, for: .window)
        .toolbarBackground(RunaColor.surfacePrimary, for: .windowToolbar)
        .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
        .navigationTitle(model.name)
        .navigationSubtitle((model.folder.path as NSString).abbreviatingWithTildeInPath)
        .navigationDocument(model.url)
        .toolbar {
            ToolbarItemGroup { DocumentModeControls(model: model) }
            ToolbarItemGroup { PanelControls(model: model) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            Task { for url in urls { await app.open(url) } }
            return true
        }
        .sheet(item: $model.comparison) { ComparisonSheet(comparison: $0) }
        .alert(
            "Runa",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .background(WindowFinder { model.window = $0 })
        .onAppear { model.isOpen = true }
        .onDisappear { Task { await app.closed(model) } }
        .task { await model.load() }
        // *Close* for a file that is gone.
        .onChange(of: model.document.document) { old, new in if old != nil, new == nil { dismiss() } }
    }

    @ViewBuilder private var document: some View {
        if let id = model.document.document {
            VStack(spacing: 0) {
                ClaudeChangeBar(model: model, document: id)
                DocumentScreen(
                    model: model.document, appearance: EditorAppearance(fontSize: fontSize, columnWidth: columnWidth),
                    openLink: { model.openLink($0) },
                    askClaude: model.chat.isInstalled ? { model.askClaude() } : nil,
                    blockOverlay: { DiagramOverlay(block: $0, renderer: app.diagrams) }
                )
                .modifier(
                    ChangesOverlay(
                        model: model, appearance: EditorAppearance(fontSize: fontSize, columnWidth: columnWidth)))
            }
            .modifier(ProposalOverlay(model: model))
        } else {
            RunaColor.surfacePrimary
        }
    }
}

/// Reports the window of a view.
private struct WindowFinder: NSViewRepresentable {
    let found: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView { Finder(found: found) }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Finder: NSView {
        private let found: (NSWindow) -> Void

        init(found: @escaping (NSWindow) -> Void) {
            self.found = found
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

        override func viewDidMoveToWindow() {
            if let window { found(window) }
        }
    }
}

/// The diagram over its Mermaid block.
struct DiagramOverlay: View {
    let block: CodeBlock
    let renderer: MermaidRenderer
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if block.language.lowercased() == "mermaid" {
            DiagramBlockView(
                source: block.code, renderer: renderer,
                zoom: { openWindow(id: RunaApp.diagramWindow, value: block.code) }, edit: block.edit)
        }
    }
}

private struct FileClaudeInspector: View {
    @Bindable var model: FileWindowModel
    @AppStorage(AppSettings.claudeModel) private var modelName = ClaudeModels.standard

    var body: some View {
        ChatPanel(
            model: model.chat, repository: model.url, draft: $model.draft, modelName: $modelName,
            documentName: model.name, isSingleFile: true, selection: { model.document.selection()?.text },
            actions: ChatActions(
                send: { model.sendChat() }, openLink: { model.openLink($0, root: $1) },
                review: { order in
                    if let change = order.changes.first { model.showChanges(of: order, path: change.path) }
                },
                undo: { model.undo($0) }, discardWorktree: { _ in nil },
                openTerminal: { model.terminal.openClaude(in: model.folder) }),
            place: {
                Label("Changes only \(model.name)", systemImage: "doc.text").foregroundStyle(.secondary).lineLimit(1)
            })
    }
}

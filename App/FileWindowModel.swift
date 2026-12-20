import AppKit
import FeatureClaude
import FeatureEditor
import FeatureGit
import FeatureTerminal
import Foundation
import Observation
import Platform
import RunaCore

/// One Markdown file outside the user's folders, in a window of its own (specs/architecture.md §6.8).
@Observable
final class FileWindowModel: DocumentWindow {
    let url: URL
    let document: DocumentModel
    let terminal: TerminalModel
    let proposals = ProposalModel()
    let history = HistoryModel()
    var draft = ChatDraft()
    var inspectorTab = InspectorTab.outline
    var isInspectorPresented = false
    var comparison: Comparison?
    var errorMessage: String?
    /// The window is on screen. The text can live longer, until it is saved.
    @ObservationIgnored var isOpen = false
    /// A window can be in front before Runa knows it.
    @ObservationIgnored weak var window: NSWindow? {
        didSet { if let window, window.isMainWindow { app.cameToFront(window) } }
    }
    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var watcher: DirectoryWatcher?

    init(url: URL, app: AppModel) {
        self.url = url
        self.app = app
        let folder = url.deletingLastPathComponent()
        document = DocumentModel(mode: app.defaults.bool(forKey: AppSettings.openInSource) ? .source : .live)
        terminal = TerminalModel(defaultDirectory: folder)
        terminal.defaultTitle = folder.lastPathComponent
        TerminalNotifier.shared.watch(terminal) { [weak self] in self?.document.window?.makeKeyAndOrderFront(nil) }
        terminal.openFile = { [weak app] in app?.openFromTerminal($0) }
        proposals.onUsage = { [weak app] in app?.chat.usage.report($0) }
        // Only the file, not its folder: that can be the whole home folder.
        watcher = DirectoryWatcher(urls: [url]) { [weak self] _ in
            Task { @MainActor in await self?.document.checkDisk() }
        }
    }

    var chat: ChatModel { app.chat }
    /// A window of one file does not follow the state of a repository.
    var gitChange: RepositoryStatus? { nil }
    var folder: URL { url.deletingLastPathComponent() }
    var currentRoot: URL? { folder }
    var name: String { url.lastPathComponent }

    func load() async {
        await document.open(
            DocumentID(root: folder, path: name), locked: app.defaults.bool(forKey: AppSettings.openLocked))
    }

    func open(_ url: URL, heading: String?) async { await app.open(url, heading: heading) }

    // MARK: Claude

    /// The chat is about this file only. An order can change no other file.
    func sendChat() {
        guard chat.running == nil else { return }
        Task {
            // Claude reads the file on disk.
            await document.flush()
            guard document.unsavedDocuments.isEmpty else {
                errorMessage = String(
                    localized: "The document has text that is not saved. Decide in the document first.")
                return
            }
            chat.send(
                ChatModel.Request(
                    text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines), task: draft.task,
                    repository: url, root: folder, paths: [name],
                    context: ChatContext(documentPath: name, selection: draft.selection), model: claudeModel,
                    language: app.defaults.string(forKey: AppSettings.claudeLanguage) ?? "", onlyFile: name))
            draft.text = ""
            draft.selection = nil
        }
    }

    func undo(_ order: ChatMessage) {
        Task {
            await document.flush()
            await chat.undo(order.id, repository: url)
        }
    }

    // MARK: Close

    /// Ends what belongs to the window. The text must be saved before.
    func end() {
        watcher = nil
        proposals.dismiss()
        if chat.running?.repository == url.path { chat.stop() }
        for session in terminal.sessions { terminal.closeTab(session.id) }
    }
}

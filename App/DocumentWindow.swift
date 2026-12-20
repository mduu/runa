import AppKit
import FeatureClaude
import FeatureEditor
import FeatureGit
import FeatureTerminal
import Foundation
import RunaCore

/// What the main window and the window of a single file have in common: a document, Claude and a terminal.
protocol DocumentWindow: AnyObject {
    var document: DocumentModel { get }
    var terminal: TerminalModel { get }
    var proposals: ProposalModel { get }
    var chat: ChatModel { get }
    var history: HistoryModel { get }
    /// The git state of the working copy, if Runa knows it. A new one means that the history can be old.
    var gitChange: RepositoryStatus? { get }
    /// Where the terminal and Claude start.
    var currentRoot: URL? { get }
    var draft: ChatDraft { get set }
    var inspectorTab: InspectorTab { get set }
    var isInspectorPresented: Bool { get set }
    var comparison: Comparison? { get set }
    var errorMessage: String? { get set }
    /// Opens a file that a link or the user names.
    func open(_ url: URL, heading: String?) async
}

enum InspectorTab: Hashable { case outline, claude, history }

/// Two versions of a file.
struct Comparison: Identifiable {
    let path: String
    let text: String
    let place: String
    let other: URL
    let otherPlace: String
    var id: String { place + other.path }
}

extension DocumentWindow {
    /// For the chat.
    var claudeModel: String {
        UserDefaults.standard.string(forKey: AppSettings.claudeModel) ?? ClaudeModels.standard
    }

    /// For a new version of a text, and for commit messages.
    var writingModel: String {
        UserDefaults.standard.string(forKey: AppSettings.writingModel) ?? ClaudeModels.writing
    }

    func showChat() {
        inspectorTab = .claude
        isInspectorPresented = true
    }

    // MARK: Writing tools

    func askClaude() {
        guard chat.isInstalled, !document.isReadOnly, let id = document.document,
            let part = document.selectionOrSection()
        else { return }
        proposals.present(ProposalSource(document: id.url, range: part.range, text: part.text))
    }

    func acceptProposal() {
        guard let (source, text) = proposals.accept(), document.document?.url == source.document else { return }
        Task {
            let part = DocumentSelection(range: source.range, text: source.text)
            if await !document.replace(part, with: text) {
                errorMessage = String(localized: "The document changed. Runa did not use the proposal.")
            }
        }
    }

    /// A proposal belongs to the text that it was made for.
    func dropStaleProposal() {
        guard let source = proposals.source else { return }
        let part = DocumentSelection(range: source.range, text: source.text)
        if document.document?.url != source.document || !document.holds(part) { proposals.dismiss() }
    }

    /// The text from before the last order against the file now.
    func showChanges(of order: ChatMessage, path: String) {
        comparison = Comparison(
            path: path, text: Self.text(before: order, path: path, in: chat),
            place: String(localized: "before the change by Claude"),
            other: order.root.appending(path: path), otherPlace: String(localized: "now"))
    }

    /// Shows in the document which lines the last order changed.
    func markChanges() async {
        guard let id = document.document, let order = chat.lastOrder(for: id.path, in: id.root) else {
            document.textBeforeClaude = nil
            return
        }
        let text = Self.text(before: order, path: id.path, in: chat)
        if document.document == id { document.textBeforeClaude = text }
    }

    /// Empty for a file that the order made.
    private static func text(before order: ChatMessage, path: String, in chat: ChatModel) -> String {
        let file = chat.archive.original(of: path, order: order.id)
        return (try? Data(contentsOf: file)).flatMap(TextFile.init)?.text ?? ""
    }

    // MARK: Links

    /// `root`: the folder of a link in the chat. Without it, the link is in the open document.
    func openLink(_ target: String, root: URL? = nil) {
        guard let current = root.map({ DocumentID(root: $0, path: "README.md") }) ?? document.document else { return }
        switch MarkdownLink.resolve(target, from: current) {
        case .heading(let anchor): document.scroll(toAnchor: anchor)
        case .external(let url): NSWorkspace.shared.open(url)
        case .unsupported: NSSound.beep()
        case .file(let url, let heading):
            guard FileManager.default.fileExists(atPath: url.path) else {
                errorMessage = String(localized: "The file does not exist: \(url.path)")
                return
            }
            guard MarkdownFile.isMarkdown(url.path) else {
                // Not a document of Runa's: show where it is, never run it.
                NSWorkspace.shared.activateFileViewerSelecting([url])
                return
            }
            Task { await open(url, heading: heading) }
        }
    }
}

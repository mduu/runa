import AppKit
import FeatureClaude
import FeatureDiagrams
import FeatureEditor
import FeatureGit
import FeatureLibrary
import FeatureSearch
import FeatureTerminal
import FeatureUpdates
import FeatureWorktrees
import Foundation
import Observation
import Platform
import RunaCore

/// The composition root: owns the models of the slices and routes between them.
@Observable
final class AppModel: DocumentWindow {
    let library: LibraryModel
    let document: DocumentModel
    let git: GitModel
    let terminal: TerminalModel
    let worktrees = WorktreesModel()
    let chat = ChatModel()
    let proposals = ProposalModel()
    let search = SearchModel()
    let diagrams = MermaidRenderer()
    let updates = UpdateModel.live()

    var isQuickOpenPresented = false
    var isWorktreePickerPresented = false
    var isInspectorPresented = false
    var inspectorTab = InspectorTab.outline
    var commitRoot: CommitRoot?
    var fileRequest: FileRequest?
    var newWorktree: NewWorktree?
    var removal: WorktreesModel.Removal?
    var comparison: Comparison?
    var draft = ChatDraft()
    var orderChoice: ChangeTarget?
    var orderQuestion: OrderQuestion?
    var isPreparingOrder = false
    var preferences: [String: ChangeTargetPreference]
    var defaultBranches: [String: String] = [:]
    var errorMessage: String?

    fileprivate(set) var recent: [DocumentID] = []
    fileprivate var history: [DocumentID] = []
    private var historyIndex = -1
    @ObservationIgnored let defaults: UserDefaults
    /// The files outside the user's folders that have a window.
    @ObservationIgnored var files: [URL: FileWindowModel] = [:]
    /// The file whose window is in front, for the menus. `nil`: the main window.
    var frontFile: FileWindowModel?
    @ObservationIgnored var windows = Windows()
    /// Documents that are on their way into the main window.
    @ObservationIgnored var arriving = 0
    @ObservationIgnored private var libraryStart: Task<Void, Never>?

    struct CommitRoot: Identifiable {
        let url: URL
        /// The files to tick, `nil` for every Markdown file.
        var only: Set<String>?
        var id: String { url.path }
    }

    /// A name to ask for: a new file or a rename.
    enum FileRequest: Identifiable {
        case create(root: URL, directory: String)
        case rename(DocumentID)

        var id: String {
            switch self {
            case .create(let root, let directory): "create:\(root.path)/\(directory)"
            case .rename(let document): "rename:\(document.url.path)"
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferences = Self.loadPreferences(defaults)
        let service = GitService()
        library = LibraryModel(worktreeLister: GitWorktreeLister(), statusProvider: service)
        document = DocumentModel(mode: defaults.bool(forKey: AppSettings.openInSource) ? .source : .live)
        git = GitModel(service: service)
        terminal = TerminalModel()
        recent = Self.decode([DocumentID].self, defaults.data(forKey: AppSettings.recentDocuments)) ?? []
        wire()
    }

    private func wire() {
        library.onDiskChange = { [weak self] _ in
            guard let self else { return }
            Task { await self.document.checkDisk() }
        }
        git.beforeAction = { [weak self] in await self?.document.flush() }
        git.afterAction = { [weak self] root in
            await self?.document.checkDisk()
            await self?.library.refresh(root: root)
            self?.tidyWorktrees(isRequested: true)
        }
        terminal.openFile = { [weak self] in self?.openFromTerminal($0) }
        updates.saveAll = { [weak self] in
            guard let self else { return false }
            await self.flushAll()
            return self.openDocuments.allSatisfy(\.unsavedDocuments.isEmpty)
        }
        wireWorktrees()
        wireClaude()
        search.documents = { [weak self] in self?.library.allDocuments ?? [] }
    }

    /// `urls`: what the user opened Runa with. A file outside the folders needs no main window.
    func start(_ urls: [URL]) async {
        let urls = urls + launchURLs
        if urls.isEmpty { windows.main() }
        for url in urls { await open(url) }
        if files.isEmpty {
            windows.main()
            await showLastDocument()
        }
        presentLaunchViews()
        updates.startAutomaticChecks()
    }

    /// Reads the folders and their worktrees, once. Runa does this only when it needs them.
    func startLibrary() async {
        if libraryStart == nil {
            libraryStart = Task {
                await library.refreshAll()
                tidyWorktrees()
            }
        }
        await libraryStart?.value
    }

    var isLibraryStarted: Bool { libraryStart != nil }

    /// When the main window appears without a document.
    func showLastDocument() async {
        await startLibrary()
        if document.document == nil, arriving == 0,
            let last = Self.decode(DocumentID.self, defaults.data(forKey: AppSettings.lastDocument)),
            library.location(of: last.root) != nil, FileManager.default.fileExists(atPath: last.url.path)
        {
            arriving += 1
            defer { arriving -= 1 }
            await show(last)
        }
    }

    /// `--show <view>`: a view to show at launch (used by scripts/screenshot.sh).
    private func presentLaunchViews() {
        let front = frontWindow
        let views: [String: () -> Void] = [
            "source": { front.document.mode = .source },
            "outline": { front.isInspectorPresented = true },
            "claude": { front.showChat() },
            "order": {
                front.draft.task = .order
                front.showChat()
            },
            "writing-tools": { front.askClaude() },
            "terminal": { front.terminal.show() },
            "quickopen": { self.isQuickOpenPresented = true },
            "find": { front.document.isFindPresented = true },
            "search": { self.search.isPresented = true },
            "commit": { self.commitRoot = self.currentRoot.map { CommitRoot(url: $0) } },
            "update": { self.updates.present(UpdateModel.sample) },
            "about": { self.windows.about() },
            "settings": { self.windows.settings() },
            "worktrees": { self.isWorktreePickerPresented = true },
            "new-worktree": { self.requestNewWorktree() },
            "remove-worktree": {
                if let place = self.currentPlace { self.requestRemoval(of: place.worktree, in: place.folder) }
            },
            "compare": {
                let trees = self.currentPlace.flatMap { self.library.worktrees[$0.folder.id] } ?? []
                if let other = trees.last(where: { $0.url.path != self.currentRoot?.path }) {
                    self.compare(with: other)
                }
            },
        ]
        let arguments = CommandLine.arguments
        for (flag, view) in zip(arguments, arguments.dropFirst()) where flag == "--show" { views[view]?() }
    }

    /// `--open <path>`: folders and files to open at launch (used by scripts/screenshot.sh).
    private var launchURLs: [URL] {
        let arguments = CommandLine.arguments
        return arguments.indices.filter { arguments[$0] == "--open" && arguments.indices.contains($0 + 1) }
            .map { URL(fileURLWithPath: arguments[$0 + 1]) }
    }

    // MARK: Where the user is

    /// The working copy of the open document, else the first one.
    var currentRoot: URL? {
        document.document?.root ?? library.folders.first.map(library.currentRoot(of:))
    }

    var currentStatus: RepositoryStatus? {
        currentRoot.flatMap { library.roots[$0.path]?.status }
    }

    /// Where commit, pull and push can run now. `nil` without git, while git runs, and during a rebase or merge.
    var gitRoot: URL? {
        guard let status = currentStatus, status.operation == nil, git.running == nil else { return nil }
        return currentRoot
    }

    /// `repository › branch`, for the window's subtitle.
    var locationTitle: String {
        guard let root = currentRoot, let place = library.location(of: root) else { return "" }
        guard let worktree = place.worktree else { return place.folder.name }
        return "\(place.folder.name) › \(worktree.displayName)"
    }

    // MARK: Open documents

    func show(_ id: DocumentID, isHistoryStep: Bool = false) async {
        await document.open(id, locked: defaults.bool(forKey: AppSettings.openLocked))
        guard document.document == id else { return }
        library.pinnedRoot = id.root
        worktrees.markUsed(id.root)
        // The worktree of the open document is the current one: its files, its git state, its terminal.
        if let place = library.location(of: id.root), let worktree = place.worktree,
            library.currentRoot(of: place.folder).path != id.root.path
        {
            await library.makeCurrent(worktree, in: place.folder)
            guard document.document == id else { return }
        }
        library.reveal(id)
        terminal.defaultDirectory = id.root
        terminal.defaultTitle = locationTitle
        if !isHistoryStep {
            history = Array(history.prefix(historyIndex + 1)) + [id]
            historyIndex = history.count - 1
        }
        recent = [id] + recent.filter { $0 != id }.prefix(29)
        defaults.set(try? JSONEncoder().encode(recent), forKey: AppSettings.recentDocuments)
        defaults.set(try? JSONEncoder().encode(id), forKey: AppSettings.lastDocument)
    }

    var canGoBack: Bool { historyIndex > 0 }
    var canGoForward: Bool { historyIndex + 1 < history.count }

    func goBack() { step(-1) }
    func goForward() { step(1) }

    private func step(_ offset: Int) {
        guard history.indices.contains(historyIndex + offset) else { return }
        historyIndex += offset
        let target = history[historyIndex]
        Task { await show(target, isHistoryStep: true) }
    }

    func open(_ hit: SearchHit) {
        Task {
            await show(hit.document)
            document.scroll(toLine: hit.line)
        }
    }

    /// Takes the documents of removed worktrees out of the history.
    func dropGoneDocuments() {
        let current = history.indices.contains(historyIndex) ? history[historyIndex] : nil
        history.removeAll { $0 != current && !FileManager.default.fileExists(atPath: $0.root.path) }
        historyIndex = current.flatMap { history.lastIndex(of: $0) } ?? history.count - 1
    }
}

// MARK: Files

extension AppModel {
    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Add")
        panel.message = String(localized: "Choose a git repository or a folder with Markdown files.")
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task { for url in urls { await library.add(url) } }
    }

    func requestNewFile() {
        guard let root = currentRoot else { return }
        let directory = document.document.map { ($0.path as NSString).deletingLastPathComponent } ?? ""
        fileRequest = .create(root: root, directory: directory)
    }

    func finish(_ request: FileRequest, name: String) async {
        do {
            switch request {
            case .create(let root, let directory):
                let id = try FileOperations.create(name: name, in: directory, of: root)
                await library.refresh(root: root)
                await show(id)
            case .rename(let old):
                try await replace(old) { try FileOperations.rename(old, to: name) }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func move(_ id: DocumentID, to directory: String) {
        Task {
            do {
                try await replace(id) { try FileOperations.move(id, to: directory) }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// A file gets a new name or place.
    private func replace(_ old: DocumentID, _ change: () throws -> DocumentID) async throws {
        // Save under the old name first, so that no text is left behind.
        if document.document == old { await document.flush() }
        let new = try change()
        document.renamed(old, to: new)
        history = history.map { $0 == old ? new : $0 }
        recent = recent.map { $0 == old ? new : $0 }
        await library.refresh(root: old.root)
        if document.document == new { library.reveal(new) }
    }

    func moveToTrash(_ id: DocumentID) {
        Task {
            if document.document == id { await document.flush() }
            guard !document.unsavedDocuments.contains(id) else {
                errorMessage = String(localized: "This file has text that is not saved. Decide in the document first.")
                return
            }
            do {
                try FileOperations.moveToTrash(id)
                if document.document == id { document.discard() }
                await library.refresh(root: id.root)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: Quick open

extension AppModel {
    var quickOpenItems: [QuickOpenItem] {
        let files = library.folders.flatMap { folder -> [QuickOpenItem] in
            let root = library.currentRoot(of: folder)
            return (library.roots[root.path]?.paths ?? []).map { path in
                let id = DocumentID(root: root, path: path)
                return .file(id: id.url.path, name: id.name, path: path, location: folder.name) { [weak self] in
                    Task { await self?.show(id) }
                }
            }
        }
        return files + commands
    }

    private var commands: [QuickOpenItem] {
        var items: [QuickOpenItem] = [
            .command(String(localized: "Add Folder…"), symbol: "folder.badge.plus") { self.chooseFolder() },
            .command(String(localized: "Search in All Folders"), symbol: "magnifyingglass") {
                self.search.isPresented = true
            },
            .command(String(localized: "Toggle Terminal"), symbol: "terminal") { self.terminal.toggle() },
        ]
        if currentRoot != nil {
            items.append(.command(String(localized: "New File…"), symbol: "doc.badge.plus") { self.requestNewFile() })
        }
        if currentPlace != nil {
            items += [
                .command(String(localized: "Switch Worktree…"), symbol: "arrow.triangle.branch") {
                    self.isWorktreePickerPresented = true
                },
                .command(String(localized: "New Worktree…"), symbol: "plus") { self.requestNewWorktree() },
            ]
        }
        if let root = gitRoot {
            items += [
                .command(String(localized: "Commit…"), symbol: "checkmark.circle") {
                    self.commitRoot = CommitRoot(url: root)
                },
                .command(String(localized: "Pull"), symbol: "arrow.down") { Task { await self.git.pull(root) } },
                .command(String(localized: "Push"), symbol: "arrow.up") { Task { await self.git.push(root) } },
            ]
        }
        return items
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, _ data: Data?) -> Value? {
        data.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}

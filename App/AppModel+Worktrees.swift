import FeatureEditor
import FeatureLibrary
import FeatureSearch
import FeatureWorktrees
import Foundation
import RunaCore

/// Worktrees: new, switch, compare, remove and tidy up.
extension AppModel {
    struct NewWorktree: Identifiable {
        let folder: LibraryFolder
        let start: Worktree
        var id: String { start.id }
    }

    /// Changes that went from a worktree to the main working copy, until they are committed or the user closes it.
    struct Arrival: Equatable {
        let root: URL
        let source: Worktree
    }

    /// The same file in a different worktree.
    enum Counterpart: Sendable { case same, differs, missing }

    func wireWorktrees() {
        worktrees.isInUse = { [weak self] in self?.isInUse($0) ?? true }
        worktrees.sessionCount = { [weak self] root in self?.sessions(in: root).count ?? 0 }
        worktrees.tidiesByItself = { [weak self] in self?.defaults.bool(forKey: AppSettings.tidyUp) ?? false }
        worktrees.repositories = { [weak self] in self?.repositories ?? [] }
        worktrees.afterChange = { [weak self] in
            await self?.library.refreshAll()
            self?.dropGoneDocuments()
            self?.terminal.forgetGoneFolders()
        }
    }

    /// The folder and worktree that the window shows. `nil` in a plain folder.
    var currentPlace: (folder: LibraryFolder, worktree: Worktree)? {
        guard let root = currentRoot, let place = library.location(of: root), let worktree = place.worktree else {
            return nil
        }
        return (place.folder, worktree)
    }

    private func sessions(in root: URL) -> [UUID] { terminal.sessions(in: root) }

    /// A terminal tab or an order of Runa's runs there.
    func hasSession(in root: URL) -> Bool {
        !terminal.sessions(in: root, running: true).isEmpty || chat.running?.root.path == root.path
    }

    /// Runa never calls a worktree finished while this is true.
    private func isInUse(_ root: URL) -> Bool {
        git.running != nil
            || library.folders.contains { library.currentRoot(of: $0).path == root.path }
            || document.document?.root.path == root.path
            || document.unsavedDocuments.contains { $0.root.path == root.path }
            || files.keys.contains { $0.path.hasPrefix(root.path + "/") }
            || hasSession(in: root)
    }

    // MARK: New and switch

    func requestNewWorktree(in folder: LibraryFolder? = nil) {
        guard let folder = folder ?? currentPlace?.folder, let start = library.currentWorktree(of: folder) else {
            return
        }
        newWorktree = NewWorktree(folder: folder, start: start)
    }

    func showNew(_ record: WorktreeRecord) {
        guard let place = library.location(of: record.url), let worktree = place.worktree else { return }
        switchWorktree(worktree, in: place.folder)
    }

    /// Makes a worktree current and opens the same file there, if it exists.
    func switchWorktree(_ worktree: Worktree, in folder: LibraryFolder) {
        Task { await activate(worktree, in: folder) }
    }

    func activate(_ worktree: Worktree, in folder: LibraryFolder) async {
        let old = document.document
        let wasHere = old.map { library.location(of: $0.root)?.folder.id == folder.id } ?? false
        worktrees.markUsed(worktree.url)
        await library.makeCurrent(worktree, in: folder)
        if document.document == nil { chosenRoot = worktree.url }
        guard wasHere, let old else { return }
        await showCounterpart(of: old.path, in: worktree.url)
    }

    private func showCounterpart(of path: String, in root: URL) async {
        let paths = library.roots[root.path]?.paths ?? []
        if let path = [path, "README.md"].first(where: paths.contains) {
            await show(DocumentID(root: root, path: path))
        }
    }

    /// The worktrees of the current repository, for ⌥⌘W.
    var worktreeItems: [QuickOpenItem] {
        guard let current = currentPlace else { return [] }
        let trees = (library.worktrees[current.folder.id] ?? []).filter { !$0.isStale }
        return trees.map { worktree in
            .command(worktree.displayName, symbol: worktree.id == current.worktree.id ? "checkmark" : worktree.symbol) {
                self.switchWorktree(worktree, in: current.folder)
            }
        } + [.command(String(localized: "New Worktree…"), symbol: "plus") { self.requestNewWorktree() }]
    }

    // MARK: Back to the main working copy

    /// The main working copy, while the window shows a different worktree.
    var mainWorktree: Worktree? {
        guard let place = currentPlace, !place.worktree.isMain else { return nil }
        return library.worktrees[place.folder.id]?.first(where: \.isMain)
    }

    func backToMain() {
        guard let place = currentPlace, let main = mainWorktree else { return }
        switchWorktree(main, in: place.folder)
    }

    func requestBring() {
        guard let source = currentPlace?.worktree, let target = mainWorktree else { return }
        guard chat.running?.root.path != source.url.path else {
            errorMessage = String(localized: "Claude works in this worktree now. Wait until it is done.")
            return
        }
        Task {
            await flushAll()
            let roots = [source.url.path, target.url.path]
            guard !openDocuments.flatMap(\.unsavedDocuments).contains(where: { roots.contains($0.root.path) }) else {
                errorMessage = String(
                    localized: "The document has text that is not saved. Decide in the document first.")
                return
            }
            // The heads in the list can be old.
            await library.refreshAll()
            guard let place = currentPlace, place.worktree.url == source.url, let target = mainWorktree else { return }
            bringPlan = await worktrees.prepareBring(from: place.worktree, to: target)
        }
    }

    func bring(_ plan: BringPlan) {
        Task {
            let folder = library.location(of: plan.target.url)?.folder
            let succeeded = await worktrees.bring(plan)
            bringPlan = nil
            guard succeeded, let folder else { return }
            chat.copyMarks(of: plan.files, from: plan.source.url, to: plan.target.url)
            await activate(plan.target, in: folder)
            // A file that is new, or not open yet: show what arrived.
            if let open = document.document, !plan.files.contains(open.path),
                let file = plan.files.first(where: { path in
                    MarkdownFile.isMarkdown(path) && library.roots[plan.target.url.path]?.paths.contains(path) == true
                })
            {
                await show(DocumentID(root: plan.target.url, path: file))
            }
            arrival = Arrival(root: plan.target.url, source: plan.source)
            await history.show(.current)
        }
    }

    // MARK: Compare

    /// How the open file differs in the other worktrees of its repository.
    func counterparts(of id: DocumentID) async -> [String: Counterpart] {
        guard let place = library.location(of: id.root), place.worktree != nil else { return [:] }
        let others = (library.worktrees[place.folder.id] ?? []).filter { !$0.isStale && $0.url.path != id.root.path }
        return await Task.detached {
            let mine = try? Data(contentsOf: id.url)
            return Dictionary(
                others.map { worktree -> (String, Counterpart) in
                    guard let data = try? Data(contentsOf: worktree.url.appending(path: id.path)) else {
                        return (worktree.id, .missing)
                    }
                    return (worktree.id, data == mine ? .same : .differs)
                }, uniquingKeysWith: { first, _ in first })
        }.value
    }

    func compare(with worktree: Worktree) {
        guard let id = document.document, let place = library.location(of: id.root)?.worktree else { return }
        comparison = Comparison(
            path: id.path, text: document.text, place: place.displayName,
            other: worktree.url.appending(path: id.path), otherPlace: worktree.displayName)
    }

    // MARK: Remove and tidy up

    func requestRemoval(of worktree: Worktree, in folder: LibraryFolder) {
        guard !worktree.isMain, chat.running?.root.path != worktree.url.path else { return }
        Task {
            await document.flush()
            guard !document.unsavedDocuments.contains(where: { $0.root.path == worktree.url.path }) else {
                errorMessage = String(
                    localized: "This worktree has text that is not saved. Decide in the document first.")
                return
            }
            removal = await worktrees.prepareRemoval(of: worktree, repository: folder.url)
        }
    }

    func remove(_ removal: WorktreesModel.Removal) {
        Task {
            let root = removal.worktree.url
            let folder = library.location(of: root)?.folder
            let tabs = sessions(in: root)
            let succeeded = await worktrees.remove(removal)
            self.removal = nil
            guard succeeded else { return }
            for tab in tabs { terminal.closeTab(tab) }
            if chosenRoot?.path == root.path { chosenRoot = folder.map(library.currentRoot(of:)) }
            guard let open = document.document, open.root.path == root.path else { return }
            document.discard()
            if let folder { await showCounterpart(of: open.path, in: library.currentRoot(of: folder)) }
        }
    }

    func findFinishedWorktrees(isRequested: Bool = false) {
        Task { await worktrees.findFinished(isRequested: isRequested) }
    }
}

extension Worktree {
    var symbol: String { isMain ? "house" : "arrow.triangle.branch" }
}

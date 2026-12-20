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

    /// The open document and the same file in a different worktree.
    struct Comparison: Identifiable {
        let document: DocumentID
        let text: String
        let place: String
        let worktree: Worktree
        var id: String { worktree.id }
        var other: URL { worktree.url.appending(path: document.path) }
    }

    /// The same file in a different worktree.
    enum Counterpart: Sendable { case same, differs, missing }

    func wireWorktrees() {
        worktrees.isInUse = { [weak self] in self?.isInUse($0) ?? true }
        worktrees.sessionCount = { [weak self] root in self?.sessions(in: root).count ?? 0 }
        worktrees.afterChange = { [weak self] in
            await self?.library.refreshAll()
            self?.dropGoneDocuments()
        }
    }

    /// The folder and worktree that the window shows. `nil` in a plain folder.
    var currentPlace: (folder: LibraryFolder, worktree: Worktree)? {
        guard let root = currentRoot, let place = library.location(of: root), let worktree = place.worktree else {
            return nil
        }
        return (place.folder, worktree)
    }

    private func sessions(in root: URL) -> [UUID] {
        terminal.sessions.filter { $0.directory.path == root.path || $0.directory.path.hasPrefix(root.path + "/") }
            .map(\.id)
    }

    /// The automatic cleanup never touches a worktree for which this is true.
    private func isInUse(_ root: URL) -> Bool {
        git.running != nil
            || library.folders.contains { library.currentRoot(of: $0).path == root.path }
            || document.document?.root.path == root.path
            || document.unsavedDocuments.contains { $0.root.path == root.path }
            || !sessions(in: root).isEmpty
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
        Task {
            let old = document.document
            let wasHere = old.map { library.location(of: $0.root)?.folder.id == folder.id } ?? false
            worktrees.markUsed(worktree.url)
            await library.makeCurrent(worktree, in: folder)
            guard wasHere, let old else { return }
            await showCounterpart(of: old.path, in: worktree.url)
        }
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
        comparison = Comparison(document: id, text: document.text, place: place.displayName, worktree: worktree)
    }

    // MARK: Remove and tidy up

    func requestRemoval(of worktree: Worktree, in folder: LibraryFolder) {
        guard !worktree.isMain else { return }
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
            guard let open = document.document, open.root.path == root.path else { return }
            document.discard()
            if let folder { await showCounterpart(of: open.path, in: library.currentRoot(of: folder)) }
        }
    }

    func tidyWorktrees(isRequested: Bool = false) {
        Task { await worktrees.cleanUp(isRequested: isRequested) }
    }
}

extension Worktree {
    var symbol: String { isMain ? "house" : "arrow.triangle.branch" }
}

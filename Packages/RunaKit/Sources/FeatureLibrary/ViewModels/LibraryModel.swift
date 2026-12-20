import Foundation
import Observation
import Platform
import RunaCore

/// What the library remembers between launches.
struct SavedLibrary: Codable, Sendable {
    var folders: [LibraryFolder]
    var expanded: Set<String>
    /// `nil` in a file from before 0.2.1.
    var sortsByName: Bool?
}

/// The folders, their worktrees and the trees of Markdown files, kept current by file events.
@MainActor
@Observable
public final class LibraryModel {
    /// In the order of the sidebar.
    public private(set) var folders: [LibraryFolder] = []
    /// `false`: the user's own order.
    public private(set) var sortsByName = true
    public private(set) var worktrees: [LibraryFolder.ID: [Worktree]] = [:]
    public private(set) var roots: [String: RootState] = [:]
    private var missing: Set<LibraryFolder.ID> = []
    private var expanded: Set<String> = []
    public var filter = ""

    /// The working copy of the open document: watched also when its row is closed.
    @ObservationIgnored public var pinnedRoot: URL? {
        didSet { if pinnedRoot != oldValue { updateWatcher() } }
    }

    /// Paths that changed on disk (for the open document).
    @ObservationIgnored public var onDiskChange: (([String]) -> Void)?

    /// The paths that git reports as changed, after each look at a working copy.
    @ObservationIgnored public var onStatus: ((URL, Set<String>) -> Void)?

    @ObservationIgnored private let lister: any MarkdownListing
    @ObservationIgnored private let worktreeLister: any WorktreeListing
    @ObservationIgnored private let statusProvider: any RepositoryStatusProviding
    @ObservationIgnored private let store: JSONStore<SavedLibrary>
    @ObservationIgnored private var watcher: DirectoryWatcher?
    @ObservationIgnored private var watched: Set<String> = []
    @ObservationIgnored private var pendingRoots: Set<String> = []
    @ObservationIgnored private var pendingRepositories = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    public init(
        lister: any MarkdownListing = MarkdownLister(), worktreeLister: any WorktreeListing,
        statusProvider: any RepositoryStatusProviding, directory: URL = AppSupport.directory
    ) {
        self.lister = lister
        self.worktreeLister = worktreeLister
        self.statusProvider = statusProvider
        store = JSONStore(name: "library.json", directory: directory)
        if let saved = store.load() {
            folders = saved.folders
            expanded = saved.expanded
            sortsByName = saved.sortsByName ?? true
            sortIfNeeded()
        }
    }

    public var rows: [SidebarRow] {
        SidebarRowBuilder(
            worktrees: worktrees, missing: missing, roots: roots, expanded: expanded,
            filter: filter.trimmingCharacters(in: .whitespaces)
        ).rows(for: folders)
    }

    /// Every Markdown file of every current worktree.
    public var allDocuments: [DocumentID] {
        folders.flatMap { folder in
            let root = currentRoot(of: folder)
            return (roots[root.path]?.paths ?? []).map { DocumentID(root: root, path: $0) }
        }
    }

    // MARK: Lookup

    public func currentRoot(of folder: LibraryFolder) -> URL {
        currentWorktree(of: folder)?.url ?? folder.url
    }

    public func currentWorktree(of folder: LibraryFolder) -> Worktree? {
        let trees = worktrees[folder.id] ?? []
        return trees.first { $0.url.path == folder.currentWorktreePath && !$0.isStale } ?? trees.first
    }

    /// The folder and the worktree a root belongs to. `nil` as worktree: a plain folder.
    public func location(of root: URL) -> (folder: LibraryFolder, worktree: Worktree?)? {
        for folder in folders {
            if let worktree = worktrees[folder.id]?.first(where: { $0.url.path == root.path }) {
                return (folder, worktree)
            }
            if folder.url.path == root.path { return (folder, nil) }
        }
        return nil
    }

    /// The document for a file on disk, if it lies in one of the working copies. The deepest one wins.
    public func document(at url: URL) -> DocumentID? {
        let path = url.canonical.path
        let candidates = folders.flatMap { folder in
            (worktrees[folder.id]?.map(\.url) ?? []) + [folder.url]
        }
        guard
            let root = candidates.filter({ path.hasPrefix($0.path + "/") }).max(by: { $0.path.count < $1.path.count })
        else { return nil }
        return DocumentID(root: root, path: String(path.dropFirst(root.path.count + 1)))
    }

    // MARK: Changes by the user

    /// Adds a repository (by any of its worktrees or a folder inside) or a plain folder.
    public func add(_ url: URL) async {
        let url = url.canonical
        let trees = await worktreeLister.worktrees(of: url)
        let main = trees?.first?.url ?? url
        // A linked worktree that was added shows at once.
        let current = trees?.filter { url.path == $0.url.path || url.path.hasPrefix($0.url.path + "/") }
            .max { $0.url.path.count < $1.url.path.count }
        if let index = folders.firstIndex(where: { $0.url.path == main.path }) {
            expanded.insert(SidebarRow.id(of: folders[index]))
            if let current { await makeCurrent(current, in: folders[index]) }
            return
        }
        let folder = LibraryFolder(url: main, currentWorktreePath: current?.url.path)
        folders.append(folder)
        sortIfNeeded()
        expanded.insert(SidebarRow.id(of: folder))
        if let current { expanded.insert(SidebarRow.id(of: current)) }
        save()
        await refresh(folder)
        updateWatcher()
    }

    /// Removes the folder from Runa only.
    public func remove(_ folder: LibraryFolder) {
        folders.removeAll { $0.id == folder.id }
        worktrees[folder.id] = nil
        save()
        updateWatcher()
    }

    public func move(_ folder: LibraryFolder, by offset: Int) {
        guard let index = folders.firstIndex(where: { $0.id == folder.id }),
            folders.indices.contains(index + offset)
        else { return }
        move(folder, to: folders[index + offset])
    }

    /// Puts a folder in the place of another one. From now on the order is the user's own.
    public func move(_ folder: LibraryFolder, to target: LibraryFolder) {
        guard let from = folders.firstIndex(where: { $0.id == folder.id }),
            let to = folders.firstIndex(where: { $0.id == target.id }), from != to
        else { return }
        folders.insert(folders.remove(at: from), at: to)
        sortsByName = false
        save()
    }

    public func setSortsByName(_ isOn: Bool) {
        sortsByName = isOn
        sortIfNeeded()
        save()
    }

    private func sortIfNeeded() {
        guard sortsByName else { return }
        folders.sort {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.url.path < $1.url.path : order == .orderedAscending
        }
    }

    public func setExpanded(_ row: SidebarRow, _ isExpanded: Bool) {
        if isExpanded { expanded.insert(row.id) } else { expanded.remove(row.id) }
        save()
        if isExpanded, case .worktree(_, let worktree, _, _) = row.kind, roots[worktree.url.path] == nil {
            Task {
                await refreshRoot(worktree.url, isGit: true)
                updateWatcher()
            }
        }
    }

    public func makeCurrent(_ worktree: Worktree, in folder: LibraryFolder) async {
        guard let index = folders.firstIndex(where: { $0.id == folder.id }) else { return }
        folders[index].currentWorktreePath = worktree.url.path
        expanded.insert(SidebarRow.id(of: worktree))
        save()
        await refreshRoot(worktree.url, isGit: true)
        updateWatcher()
    }

    /// Opens every folder above the file, so that its row shows.
    public func reveal(_ document: DocumentID) {
        guard let location = location(of: document.root) else { return }
        expanded.insert(SidebarRow.id(of: location.folder))
        if let worktree = location.worktree { expanded.insert(SidebarRow.id(of: worktree)) }
        var parts = document.path.split(separator: "/").dropLast()
        while !parts.isEmpty {
            expanded.insert(SidebarRow.id(root: document.root, path: parts.joined(separator: "/")))
            parts = parts.dropLast()
        }
        save()
    }

    // MARK: Refresh

    public func refreshAll() async {
        await withTaskGroup(of: Void.self) { group in
            for folder in folders { group.addTask { await self.refresh(folder) } }
        }
        updateWatcher()
    }

    public func refresh(root: URL) async {
        await refreshRoot(root, isGit: location(of: root)?.worktree != nil)
    }

    private func refresh(_ folder: LibraryFolder) async {
        guard FileManager.default.fileExists(atPath: folder.url.path) else {
            missing.insert(folder.id)
            return
        }
        missing.remove(folder.id)
        let found = await worktreeLister.worktrees(of: folder.url)
        // A git call that failed or stopped says nothing. Without `.git`, the folder is a plain one now.
        let isRepository = FileManager.default.fileExists(atPath: folder.url.appending(path: ".git").path)
        let trees = found ?? (isRepository ? worktrees[folder.id] : nil) ?? []
        // The user may have removed the folder meanwhile.
        guard let latest = folders.first(where: { $0.id == folder.id }) else { return }
        if worktrees[folder.id] != trees { worktrees[folder.id] = trees }
        for root in activeRoots(of: latest) { await refreshRoot(root, isGit: !trees.isEmpty) }
    }

    private func refreshRoot(_ root: URL, isGit: Bool) async {
        async let paths = lister.files(in: root, isGit: isGit)
        async let status = isGit ? try? statusProvider.status(of: root) : nil
        let known = isGit ? roots[root.path]?.status : nil
        let state = RootState(paths: await paths, status: await status ?? known)
        // Equal states are not assigned: the sidebar would redraw for nothing.
        if roots[root.path] != state { roots[root.path] = state }
        if let status = state.status { onStatus?(root, Set(status.changes.map(\.path))) }
    }

    /// The current worktree, and the others that are expanded.
    private func activeRoots(of folder: LibraryFolder) -> [URL] {
        let current = currentRoot(of: folder)
        let others = (worktrees[folder.id] ?? []).filter {
            !$0.isStale && $0.url != current
                && (expanded.contains(SidebarRow.id(of: $0)) || $0.url.path == pinnedRoot?.path)
        }
        return [current] + others.map(\.url)
    }

    // MARK: File events

    private func updateWatcher() {
        var paths = Set<String>()
        for folder in folders where !missing.contains(folder.id) {
            paths.formUnion(activeRoots(of: folder).map(\.path))
            if worktrees[folder.id]?.isEmpty == false { paths.insert(folder.url.appending(path: ".git").path) }
        }
        guard paths != watched else { return }
        watched = paths
        watcher =
            paths.isEmpty
            ? nil
            : DirectoryWatcher(urls: paths.sorted().map { URL(fileURLWithPath: $0) }) { [weak self] changed in
                let relevant = changed.filter { WatchFilter.effect(of: $0) != .none }
                guard !relevant.isEmpty else { return }
                Task { @MainActor in self?.handle(relevant) }
            }
    }

    private func handle(_ paths: [String]) {
        onDiskChange?(paths)
        for path in paths {
            if WatchFilter.effect(of: path) == .repository {
                pendingRepositories = true
            } else {
                pendingRoots.formUnion(watched.filter { path.hasPrefix($0 + "/") })
            }
        }
        guard refreshTask == nil else { return }
        // One refresh for a burst of events; events during the refresh lead to the next one.
        refreshTask = Task {
            while !pendingRoots.isEmpty || pendingRepositories {
                try? await Task.sleep(for: .milliseconds(250))
                let roots = pendingRoots
                let all = pendingRepositories
                pendingRoots = []
                pendingRepositories = false
                if all {
                    await refreshAll()
                } else {
                    for root in roots { await refresh(root: URL(fileURLWithPath: root, isDirectory: true)) }
                }
            }
            refreshTask = nil
        }
    }

    private func save() {
        do {
            try store.save(SavedLibrary(folders: folders, expanded: expanded, sortsByName: sortsByName))
        } catch {
            RunaLog.logger("library").error("Saving failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

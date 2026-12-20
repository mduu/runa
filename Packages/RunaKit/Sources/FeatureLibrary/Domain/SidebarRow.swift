import Foundation
import RunaCore

/// One visible row of the sidebar. The tree is flattened, so that the list stays fast with thousands of files.
public struct SidebarRow: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case repository(LibraryFolder, isMissing: Bool, status: RepositoryStatus?)
        case worktree(LibraryFolder, Worktree, isCurrent: Bool, status: RepositoryStatus?)
        case directory(root: URL, path: String, name: String, hasChanges: Bool)
        case file(DocumentID, state: GitFileState?)
        case empty(root: URL)
    }

    public let id: String
    public let depth: Int
    public let kind: Kind
    /// `nil` for a row that cannot expand.
    public let isExpanded: Bool?

    public var document: DocumentID? {
        if case .file(let document, _) = kind { return document }
        return nil
    }

    public static func id(of folder: LibraryFolder) -> String { "folder:\(folder.id.uuidString)" }
    public static func id(of worktree: Worktree) -> String { "worktree:\(worktree.url.path)" }
    public static func id(root: URL, path: String) -> String { "path:\(root.path)/\(path)" }
}

/// What is known about the files of one working copy.
public struct RootState: Equatable, Sendable {
    public var paths: [String]
    public var nodes: [FileNode]
    public var status: RepositoryStatus?

    public init(paths: [String] = [], status: RepositoryStatus? = nil) {
        self.paths = paths
        nodes = FileTree.build(paths)
        self.status = status
    }
}

extension RootState {
    /// Every folder with Markdown in it, as paths from the working copy.
    var directories: [String] {
        func collect(_ nodes: [FileNode]) -> [String] {
            nodes.flatMap { node in node.children.map { [node.path] + collect($0) } ?? [] }
        }
        return collect(nodes)
    }
}

/// Turns the state of the library into rows (pure).
struct SidebarRowBuilder {
    var worktrees: [LibraryFolder.ID: [Worktree]]
    var missing: Set<LibraryFolder.ID>
    var roots: [String: RootState]
    var expanded: Set<String>
    var filter: String

    private var isFiltering: Bool { !filter.isEmpty }

    func rows(for folders: [LibraryFolder]) -> [SidebarRow] {
        folders.flatMap(rows(for:))
    }

    private func rows(for folder: LibraryFolder) -> [SidebarRow] {
        let id = SidebarRow.id(of: folder)
        let isMissing = missing.contains(folder.id)
        let trees = worktrees[folder.id] ?? []
        let isOpen = !isMissing && (isFiltering || expanded.contains(id))
        let current = trees.first { $0.url.path == folder.currentWorktreePath } ?? trees.first
        // With several worktrees, an open repository shows the status in their rows.
        let status = trees.count > 1 && isOpen ? nil : roots[(current?.url ?? folder.url).path]?.status
        let head = SidebarRow(
            id: id, depth: 0, kind: .repository(folder, isMissing: isMissing, status: status),
            isExpanded: isMissing ? nil : isOpen)
        guard isOpen else { return [head] }
        guard trees.count > 1 else {
            // Only the main working copy: no extra level.
            return [head] + tree(of: current?.url ?? folder.url, depth: 1)
        }
        return [head]
            + trees.filter { !$0.isStale }.flatMap { worktree in
                let id = SidebarRow.id(of: worktree)
                let isCurrent = worktree == current
                let isOpen = isFiltering ? isCurrent : expanded.contains(id)
                let row = SidebarRow(
                    id: id, depth: 1,
                    kind: .worktree(
                        folder, worktree, isCurrent: isCurrent, status: roots[worktree.url.path]?.status),
                    isExpanded: isOpen)
                return [row] + (isOpen ? tree(of: worktree.url, depth: 2) : [])
            }
    }

    private func tree(of root: URL, depth: Int) -> [SidebarRow] {
        guard let state = roots[root.path] else { return [] }
        let states = Dictionary(
            (state.status?.changes ?? []).map { ($0.path, $0.state) }, uniquingKeysWith: { first, _ in first })
        let rows = rows(of: state.nodes, root: root, depth: depth, states: states)
        if rows.isEmpty, !isFiltering {
            return [
                SidebarRow(id: "empty:\(root.path)", depth: depth, kind: .empty(root: root), isExpanded: nil)
            ]
        }
        return rows
    }

    private func rows(
        of nodes: [FileNode], root: URL, depth: Int, states: [String: GitFileState]
    ) -> [SidebarRow] {
        nodes.flatMap { node -> [SidebarRow] in
            let id = SidebarRow.id(root: root, path: node.path)
            guard let children = node.children else {
                if isFiltering, !node.name.localizedCaseInsensitiveContains(filter) { return [] }
                return [
                    SidebarRow(
                        id: id, depth: depth,
                        kind: .file(DocumentID(root: root, path: node.path), state: states[node.path]),
                        isExpanded: nil)
                ]
            }
            let isOpen = isFiltering || expanded.contains(id)
            let inner = isOpen ? rows(of: children, root: root, depth: depth + 1, states: states) : []
            if isFiltering, inner.isEmpty { return [] }
            let hasChanges = states.keys.contains { $0.hasPrefix(node.path + "/") && MarkdownFile.isMarkdown($0) }
            let row = SidebarRow(
                id: id, depth: depth,
                kind: .directory(root: root, path: node.path, name: node.name, hasChanges: hasChanges),
                isExpanded: isOpen)
            return [row] + inner
        }
    }
}

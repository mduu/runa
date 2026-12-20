import Foundation
import RunaCore

/// Builds the tree of one working copy from the relative paths of its Markdown files.
public enum FileTree {
    private static let first = ["readme.md", "agents.md", "claude.md"]

    public static func build(_ paths: [String]) -> [FileNode] {
        nodes(paths.map { (path: $0, parts: $0.split(separator: "/").map(String.init)[...]) })
    }

    private static func nodes(_ entries: [(path: String, parts: ArraySlice<String>)]) -> [FileNode] {
        var files: [FileNode] = []
        var folders: [String: [(path: String, parts: ArraySlice<String>)]] = [:]
        for entry in entries {
            guard let name = entry.parts.first else { continue }
            if entry.parts.count == 1 {
                files.append(FileNode(path: entry.path, name: name))
            } else {
                folders[name, default: []].append((entry.path, entry.parts.dropFirst()))
            }
        }
        let directories = folders.map { name, children in
            let depth = children[0].parts.count
            let all = children[0].path.split(separator: "/").map(String.init)
            return FileNode(
                path: all.dropLast(depth).joined(separator: "/"), name: name, children: nodes(children))
        }
        return (files + directories).sorted(by: precedes)
    }

    /// README, AGENTS and CLAUDE first, then folders, then files by name.
    private static func precedes(_ lhs: FileNode, _ rhs: FileNode) -> Bool {
        let (left, right) = (rank(lhs), rank(rhs))
        if left != right { return left < right }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }

    private static func rank(_ node: FileNode) -> Int {
        if node.isFolder { return first.count }
        return first.firstIndex(of: node.name.lowercased()) ?? first.count + 1
    }
}

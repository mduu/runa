import Foundation
import Platform
import RunaCore
import Testing

@testable import FeatureLibrary

struct FileTreeTests {
    @Test func sortsAgentFilesThenFoldersThenFiles() {
        let tree = FileTree.build([
            "zebra.md", "specs/ux.md", "CLAUDE.md", "README.md", "AGENTS.md", "apple.md", ".claude/skills/a/SKILL.md",
            "specs/design/icon.md",
        ])
        #expect(
            tree.map(\.name) == ["README.md", "AGENTS.md", "CLAUDE.md", ".claude", "specs", "apple.md", "zebra.md"])
        let specs = tree.first { $0.name == "specs" }
        #expect(specs?.children?.map(\.path) == ["specs/design", "specs/ux.md"])
        #expect(specs?.children?.first?.children?.map(\.path) == ["specs/design/icon.md"])
    }
}

struct WatchFilterTests {
    @Test(arguments: [
        ("/r/specs/a.md", WatchFilter.Effect.files),
        ("/r/.git/index", .repository),
        ("/r/.git/refs/heads/main", .repository),
        ("/r/.git/worktrees/x/HEAD", .repository),
        ("/r/.git/index.lock", .none),
        ("/r/.git/objects/ab/cd", .none),
        ("/r/node_modules/x/README.md", .none),
    ])
    func classifiesPaths(path: String, effect: WatchFilter.Effect) {
        #expect(WatchFilter.effect(of: path) == effect)
    }
}

struct FileOperationsTests {
    @Test func addsTheExtensionAndRejectsPaths() throws {
        #expect(try FileOperations.fileName(" notes ") == "notes.md")
        #expect(try FileOperations.fileName("a.markdown") == "a.markdown")
        #expect(throws: FileOperationError.invalidName) { try FileOperations.fileName("../x") }
        #expect(throws: FileOperationError.invalidName) { try FileOperations.fileName("") }
    }

    @Test func neverOverwritesAFile() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let document = try FileOperations.create(name: "a", in: "", of: root)
        #expect(throws: FileOperationError.exists("a.md")) { try FileOperations.create(name: "a", in: "", of: root) }
        _ = try FileOperations.create(name: "b", in: "", of: root)
        #expect(throws: FileOperationError.exists("b.md")) { try FileOperations.rename(document, to: "b") }
        #expect(try FileOperations.rename(document, to: "c").path == "c.md")
    }
}

extension FileOperationsTests {
    @Test func makesTheFoldersOfANewFile() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(try FileOperations.create(name: "x / y/today", in: "notes", of: root).path == "notes/x/y/today.md")
        for name in ["../a", "a//b", "/a", "a/", "./a", ".git/a", "a:b/c"] {
            #expect(throws: FileOperationError.invalidName) { try FileOperations.create(name: name, in: "", of: root) }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["notes"])
    }

    @Test func movesAFileAndNeverOverwritesOne() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try FileOperations.create(name: "a", in: "", of: root)
        _ = try FileOperations.create(name: "other", in: "docs", of: root)
        let moved = try FileOperations.move(file, to: "docs")
        #expect(moved.path == "docs/a.md" && FileManager.default.fileExists(atPath: moved.url.path))
        #expect(try FileOperations.move(moved, to: "docs") == moved)
        _ = try FileOperations.create(name: "a", in: "", of: root)
        #expect(throws: FileOperationError.exists("a.md")) { try FileOperations.move(moved, to: "") }
        #expect(FileManager.default.fileExists(atPath: moved.url.path))
    }

    @Test func listsTheFoldersForAMove() {
        let state = RootState(paths: ["README.md", "docs/a.md", "docs/deep/b.md", ".claude/c.md"])
        #expect(state.directories == [".claude", "docs", "docs/deep"])
    }
}

private struct FakeWorktrees: WorktreeListing {
    var list: [Worktree]?
    func worktrees(of folder: URL) async -> [Worktree]? { list }
}

private struct FakeStatus: RepositoryStatusProviding {
    func status(of root: URL) async throws -> RepositoryStatus {
        RepositoryStatus(branch: "main", changes: [GitFileChange(path: "specs/a.md", state: .modified)])
    }
}

/// Works until it is told to fail.
private actor FlakyGit: WorktreeListing, RepositoryStatusProviding {
    private let worktree: Worktree
    private var fails = false

    init(_ worktree: Worktree) { self.worktree = worktree }

    func fail() { fails = true }
    func worktrees(of folder: URL) async -> [Worktree]? { fails ? nil : [worktree] }
    func status(of root: URL) async throws -> RepositoryStatus {
        if fails { throw CancellationError() }
        return RepositoryStatus(branch: "main")
    }
}

private struct FakeLister: MarkdownListing {
    func files(in root: URL, isGit: Bool) async -> [String] { ["README.md", "specs/a.md"] }
}

@MainActor
struct LibraryModelTests {
    @Test func plainFolderShowsItsFilesAndFollowsTheDisk() async throws {
        let root = try temporaryFolder().canonical
        let support = try temporaryFolder()
        defer { for url in [root, support] { try? FileManager.default.removeItem(at: url) } }
        try Data("# A".utf8).write(to: root.appending(path: "a.md"))
        let model = LibraryModel(
            worktreeLister: FakeWorktrees(), statusProvider: FakeStatus(), directory: support)
        await model.add(root)
        #expect(model.rows.compactMap(\.document?.path) == ["a.md"])

        try await Task.sleep(for: .milliseconds(300))
        try Data("# B".utf8).write(to: root.appending(path: "b.md"))
        for _ in 0..<50 where model.rows.compactMap(\.document).count < 2 {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(model.rows.compactMap(\.document?.path) == ["a.md", "b.md"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted() == ["a.md", "b.md"])
    }

    @Test func worktreesAreALevelAndTheCurrentOneIsRemembered() async throws {
        let root = try temporaryFolder().canonical
        let support = try temporaryFolder()
        defer { for url in [root, support] { try? FileManager.default.removeItem(at: url) } }
        let linked = Worktree(url: URL(fileURLWithPath: "/trees/x"), branch: "x", head: "2", isMain: false)
        let trees = FakeWorktrees(list: [Worktree(url: root, branch: "main", head: "1", isMain: true), linked])
        let model = LibraryModel(
            lister: FakeLister(), worktreeLister: trees, statusProvider: FakeStatus(), directory: support)
        await model.add(root)
        let folder = try #require(model.folders.first)
        #expect(model.currentRoot(of: folder) == root)
        await model.makeCurrent(linked, in: folder)

        // The repository shows the status while its worktrees are hidden.
        func shownStatus() -> RepositoryStatus? {
            if case .repository(_, _, let status) = model.rows[0].kind { return status }
            return nil
        }
        #expect(shownStatus() == nil)
        model.setExpanded(model.rows[0], false)
        #expect(model.rows.count == 1 && shownStatus()?.branch == "main")
        model.setExpanded(model.rows[0], true)

        let restored = LibraryModel(
            lister: FakeLister(), worktreeLister: trees, statusProvider: FakeStatus(), directory: support)
        await restored.refreshAll()
        #expect(restored.currentRoot(of: try #require(restored.folders.first)).path == "/trees/x")
        let current = restored.rows.compactMap { row -> String? in
            if case .worktree(_, let worktree, true, _) = row.kind { return worktree.displayName }
            return nil
        }
        #expect(current == ["x"])
    }

    /// A git call that fails or stops says nothing about the repository.
    @Test(arguments: [true, false]) func aFailedLookKeepsWhatIsKnown(isCancelled: Bool) async throws {
        let root = try temporaryFolder().canonical
        let support = try temporaryFolder()
        defer { for url in [root, support] { try? FileManager.default.removeItem(at: url) } }
        try FileManager.default.createDirectory(at: root.appending(path: ".git"), withIntermediateDirectories: true)
        let git = FlakyGit(Worktree(url: root, branch: "main", head: "1", isMain: true))
        let model = LibraryModel(lister: FakeLister(), worktreeLister: git, statusProvider: git, directory: support)
        await model.add(root)
        let folder = try #require(model.folders.first)
        #expect(model.currentWorktree(of: folder)?.branch == "main" && model.roots[root.path]?.status != nil)

        await git.fail()
        let refresh = Task {
            if isCancelled { withUnsafeCurrentTask { $0?.cancel() } }
            await model.refreshAll()
        }
        await refresh.value
        #expect(model.currentWorktree(of: folder)?.branch == "main" && model.roots[root.path]?.status != nil)

        // Without `.git`, it is a plain folder now.
        try FileManager.default.removeItem(at: root.appending(path: ".git"))
        await model.refreshAll()
        #expect(model.currentWorktree(of: folder) == nil && model.roots[root.path]?.status == nil)
    }

    @Test func foldersAreSortedByNameUntilTheUserMovesOne() async throws {
        let base = try temporaryFolder().canonical
        let support = try temporaryFolder()
        defer { for url in [base, support] { try? FileManager.default.removeItem(at: url) } }
        func model() -> LibraryModel {
            LibraryModel(
                lister: FakeLister(), worktreeLister: FakeWorktrees(), statusProvider: FakeStatus(), directory: support)
        }
        func add(_ name: String, to model: LibraryModel) async throws {
            let url = base.appending(path: name, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            await model.add(url)
        }
        let first = model()
        for name in ["sylvra", "app10", "Mina", "app2"] { try await add(name, to: first) }
        #expect(first.folders.map(\.name) == ["app2", "app10", "Mina", "sylvra"])

        first.move(first.folders[3], to: first.folders[1])
        #expect(first.folders.map(\.name) == ["app2", "sylvra", "app10", "Mina"])
        first.move(first.folders[0], by: 1)
        try await add("aaa", to: first)
        let own = ["sylvra", "app2", "app10", "Mina", "aaa"]
        #expect(!first.sortsByName && first.folders.map(\.name) == own)

        let second = model()
        #expect(second.folders.map(\.name) == own)
        second.setSortsByName(true)
        #expect(model().folders.map(\.name) == ["aaa", "app2", "app10", "Mina", "sylvra"])
    }

    /// 0.2.0 wrote no setting and kept the order in which the user added the folders.
    @Test func anOlderLibraryIsSortedByName() throws {
        let support = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: support) }
        let folders = ["/r/b", "/r/a"].map { LibraryFolder(url: URL(fileURLWithPath: $0)) }
        struct Old: Codable, Sendable {
            let folders: [LibraryFolder]
            let expanded: Set<String>
        }
        try JSONStore<Old>(name: "library.json", directory: support).save(Old(folders: folders, expanded: []))
        let model = LibraryModel(worktreeLister: FakeWorktrees(), statusProvider: FakeStatus(), directory: support)
        #expect(model.folders.map(\.name) == ["a", "b"])
    }

    @Test func filterKeepsTheFoldersAboveAMatch() async throws {
        let root = try temporaryFolder().canonical
        let support = try temporaryFolder()
        defer { for url in [root, support] { try? FileManager.default.removeItem(at: url) } }
        let model = LibraryModel(
            lister: FakeLister(), worktreeLister: FakeWorktrees(), statusProvider: FakeStatus(), directory: support)
        await model.add(root)
        model.filter = "a.md"
        #expect(model.rows.count == 3)
        #expect(model.rows.last?.document?.path == "specs/a.md")
    }
}

private func temporaryFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "runa-\(UUID())", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

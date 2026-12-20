import Foundation
import Platform
import RunaCore

public enum WorktreeError: LocalizedError, Equatable {
    case outsideRunasFolder
    case mainWorkingCopy
    case changedMeanwhile

    public var errorDescription: String? {
        switch self {
        case .outsideRunasFolder: String(localized: "This worktree does not lie in Runa's folder.")
        case .mainWorkingCopy: String(localized: "Runa cannot remove the main working copy.")
        case .changedMeanwhile:
            String(localized: "The worktree changed while the sheet was open. Look at the list again.")
        }
    }
}

/// Creates, reads and removes worktrees with the user's git.
public struct WorktreeService: Sendable {
    private let git: GitRunner
    private let processes: any ProcessRunning
    /// Where Runa keeps its worktrees: never in a repository.
    let directory: URL

    public init(
        git: GitRunner = GitRunner(), processes: any ProcessRunning = SystemProcessRunner(),
        directory: URL = AppSupport.directory.appending(path: "worktrees", directoryHint: .isDirectory)
    ) {
        self.git = git
        self.processes = processes
        self.directory = directory
    }

    // MARK: Create

    /// A new worktree on a branch of its own, from the head of `start`. Uncommitted changes stay where they are.
    public func create(for purpose: String, from start: URL, repository: URL, now: Date = .now) async throws
        -> WorktreeRecord
    {
        let commit = try await read(["rev-parse", "--verify", "HEAD^{commit}"], in: start)
        let parent = directory.appending(path: repository.lastPathComponent, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let slug = try await freeSlug(BranchSlug.make(purpose), in: parent, repository: repository)
        let branch = "runa/" + slug
        let folder = parent.canonical.appending(path: slug, directoryHint: .isDirectory)
        try await git.write(["worktree", "add", "-b", branch, "--", folder.path, commit], in: repository)
        return WorktreeRecord(
            path: folder.canonical.path, repository: repository.path, branch: branch, startCommit: commit,
            created: now, lastUsed: now, purpose: purpose)
    }

    private func freeSlug(_ slug: String, in parent: URL, repository: URL) async throws -> String {
        let refs = try await read(["for-each-ref", "--format=%(refname)", "refs/heads/runa/"], in: repository)
        let taken = Set(refs.split(separator: "\n").map { $0.lowercased() })
        func isFree(_ name: String) -> Bool {
            !taken.contains("refs/heads/runa/" + name)
                && !FileManager.default.fileExists(atPath: parent.appending(path: name).path)
        }
        var number = 1
        var name = slug
        while !isFree(name) {
            number += 1
            name = "\(slug)-\(number)"
        }
        return name
    }

    // MARK: Read

    public func contents(of root: URL) async -> WorktreeContents {
        var result = WorktreeContents()
        result.head = try? await read(["rev-parse", "--verify", "HEAD"], in: root)
        result.branch = try? await read(["symbolic-ref", "--quiet", "--short", "HEAD"], in: root)
        // Explicit: a user's `status.showUntrackedFiles=no` would hide new files.
        if let status = try? await git.read(["status", "--porcelain", "--untracked-files=all", "-z"], in: root) {
            result.changedFiles = Self.paths(inStatus: status)
        }
        if let ignored = try? await git.read(
            [
                "ls-files", "--others", "--ignored", "--exclude-standard", "-z", "--", ":(icase)*.md",
                ":(icase)*.markdown",
            ], in: root)
        {
            result.ignoredMarkdown = ignored.split(separator: "\0").map(String.init).filter { !Self.isGenerated($0) }
        }
        result.unpushedCommits = (try? await read(["rev-list", "--count", "HEAD", "--not", "--remotes"], in: root))
            .flatMap { Int($0) }
        // The branch itself does not count as another place. With `--branches`, the pattern has no `refs/heads/`.
        let own =
            ["log", "--format=%h %s", "HEAD", "--not", "--remotes"]
            + (result.branch.map { ["--exclude=" + Self.globEscaped($0)] } ?? []) + ["--branches", "--"]
        result.ownCommits = (try? await read(own, in: root))?.split(separator: "\n").map(String.init)
        guard let branch = result.branch else { return result }
        let track = try? await read(["for-each-ref", "--format=%(upstream:track)", "refs/heads/" + branch], in: root)
        result.isUpstreamGone = track?.contains("[gone]") == true
        for ref in await defaultBranches(in: root) where ref != "refs/heads/" + branch {
            if (try? await git.read(["merge-base", "--is-ancestor", "HEAD", ref], in: root)) != nil {
                result.isMerged = true
                break
            }
        }
        return result
    }

    /// The name of the default branch: `origin/HEAD`, else `main` or `master`.
    public func defaultBranch(in root: URL) async -> String? {
        if let head = try? await read(["symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"], in: root),
            head.hasPrefix("origin/")
        {
            return String(head.dropFirst("origin/".count))
        }
        for name in ["main", "master"] {
            for ref in ["refs/heads/" + name, "refs/remotes/origin/" + name] where await exists(ref, in: root) {
                return name
            }
        }
        return nil
    }

    private func defaultBranches(in root: URL) async -> [String] {
        guard let name = await defaultBranch(in: root) else { return [] }
        return ["refs/remotes/origin/" + name, "refs/heads/" + name]
    }

    private func exists(_ ref: String, in root: URL) async -> Bool {
        (try? await git.read(["rev-parse", "--verify", "--quiet", ref], in: root)) != nil
    }

    /// True when a process of the user works in the worktree, for example a shell in an external terminal. Also true
    /// when nobody can tell.
    func hasProcess(in root: URL) async -> Bool {
        let arguments = ["-a", "-u", String(getuid()), "-d", "cwd", "-Fn", "-w"]
        guard
            let result = try? await processes.run(
                URL(fileURLWithPath: "/usr/sbin/lsof"), arguments: arguments, workingDirectory: nil, environment: [:])
        else { return true }
        let folders = result.standardOutput.split(separator: "\n").filter { $0.hasPrefix("n/") }.map { $0.dropFirst() }
        // Runa itself has a folder: an empty answer is no answer.
        guard !folders.isEmpty else { return true }
        return folders.contains { $0 == root.path || $0.hasPrefix(root.path + "/") }
    }

    // MARK: Remove

    /// Removes a worktree of Runa's, then its branch if git agrees that nothing is lost. `force` needs the user's
    /// explicit yes.
    public func remove(_ record: WorktreeRecord, force: Bool = false) async throws {
        let base = directory.canonical.path + "/"
        guard record.url.canonical.path.hasPrefix(base) else { throw WorktreeError.outsideRunasFolder }
        try await removeFolder(record.url, repository: record.repositoryURL, force: force)
        // `-d`, not `-D`: git refuses when the branch has commits that are nowhere else.
        _ = try? await git.write(["branch", "-d", "--", record.branch], in: record.repositoryURL)
        // Only an empty folder goes: rmdir refuses anything else.
        _ = record.url.deletingLastPathComponent().withUnsafeFileSystemRepresentation { $0.map { rmdir($0) } }
    }

    /// Removes a worktree that somebody else made. Its branch stays, and git refuses if files would be lost.
    public func removeForeign(_ worktree: Worktree, repository: URL) async throws {
        guard !worktree.isMain else { throw WorktreeError.mainWorkingCopy }
        try await removeFolder(worktree.url, repository: repository, force: false)
    }

    /// No `git worktree prune` here: it would also drop the user's worktrees on a disk that is not connected.
    private func removeFolder(_ folder: URL, repository: URL, force: Bool) async throws {
        try await git.write(
            ["worktree", "remove"] + (force ? ["--force"] : []) + ["--", folder.path], in: repository)
    }

    // MARK: Helpers

    private func read(_ arguments: [String], in root: URL) async throws -> String {
        try await git.read(arguments, in: root).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func paths(inStatus output: String) -> [String] {
        var result: [String] = []
        var entries = output.split(separator: "\0").makeIterator()
        while let entry = entries.next() {
            result.append(String(entry.dropFirst(3)))
            // A rename has the old path as an entry of its own.
            if entry.prefix(2).contains(where: { $0 == "R" || $0 == "C" }) { _ = entries.next() }
        }
        return result
    }

    /// Folders of tools. Their Markdown comes back with the next install or build.
    private static func isGenerated(_ path: String) -> Bool {
        path.split(separator: "/").dropLast().contains {
            ["node_modules", ".build", "DerivedData", "Pods", ".venv", "venv", "target", "dist"].contains(String($0))
        }
    }

    private static func globEscaped(_ name: String) -> String {
        name.reduce(into: "") { result, character in
            if "*?[\\".contains(character) { result.append("\\") }
            result.append(character)
        }
    }
}

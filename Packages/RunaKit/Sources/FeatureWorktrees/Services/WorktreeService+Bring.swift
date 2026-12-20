import Foundation
import Platform
import RunaCore

/// Takes the changes of a worktree to the main working copy (specs/architecture.md §10.5). It commits nothing, and it
/// does everything or nothing.
extension WorktreeService {
    func prepareBring(from source: Worktree, to target: Worktree) async throws -> BringPlan {
        let base = try await base(of: source, target)
        let changed = try await list(
            ["diff", "--name-only", "-z", "--no-renames", "--no-ext-diff", "--ignore-submodules", base, "--"],
            in: source.url)
        // A path with a `/` at its end is a repository in the repository.
        let new = try await list(["ls-files", "--others", "--exclude-standard", "-z"], in: source.url)
            .filter { !$0.hasSuffix("/") }
        let commits = try await git.read(["rev-list", "--count", target.head + ".." + source.head], in: source.url)
        let changedInTarget = Set(
            try await list(
                ["diff", "--name-only", "-z", "--no-renames", "--no-ext-diff", base, target.head, "--"], in: source.url)
        )
        let all = Set(changed + new).sorted()
        let same = Set(all.filter { Self.isSame($0, source.url, target.url) })
        let pending = all.filter { !same.contains($0) }

        func plan(_ problem: BringPlan.Problem?) -> BringPlan {
            BringPlan(
                source: source, target: target, files: pending, alreadyThere: same.sorted(),
                commits: Int(commits.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, problem: problem,
                newFiles: new.filter { !same.contains($0) }.sorted(),
                mergedFiles: pending.filter { changedInTarget.contains($0) && !new.contains($0) })
        }
        guard !pending.isEmpty else { return plan(.nothingToBring) }

        let status = try await git.read(["status", "--porcelain", "--untracked-files=all", "-z"], in: target.url)
        let dirty = Set(Self.paths(inStatus: status))
        let blocked = pending.filter { path in
            // Also a file that git ignores there.
            dirty.contains(path) || (new.contains(path) && Self.exists(path, in: target.url))
        }
        guard blocked.isEmpty else { return plan(.changedThere(blocked)) }
        let result = plan(nil)
        return try await withPatch(of: result, base: base) { patch in
            guard let patch else { return result }
            do {
                try await git.read(Self.apply(patch, check: true), in: target.url)
                return result
            } catch GitError.failed {
                return plan(.conflict)
            }
        }
    }

    /// Does what the sheet showed, and nothing that came later.
    func bring(_ plan: BringPlan) async throws {
        guard plan.problem == nil, try await prepareBring(from: plan.source, to: plan.target) == plan else {
            throw WorktreeError.changedMeanwhile
        }
        let base = try await base(of: plan.source, plan.target)
        try await withPatch(of: plan, base: base) { patch in
            // Without `--reject`, git changes all files or none.
            if let patch { try await git.write(Self.apply(patch), in: plan.target.url) }
            do {
                // The other files come over byte by byte: a patch would follow the user's setting for line endings.
                let merged = Set(plan.mergedFiles)
                try Self.copy(plan.files.filter { !merged.contains($0) }, from: plan.source.url, to: plan.target.url)
            } catch {
                if let patch { try await git.write(Self.apply(patch, reverse: true), in: plan.target.url) }
                throw error
            }
        }
    }

    // MARK: Steps

    private func base(of source: Worktree, _ target: Worktree) async throws -> String {
        try await git.read(["merge-base", source.head, target.head], in: source.url)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func list(_ arguments: [String], in root: URL) async throws -> [String] {
        try await git.read(arguments, in: root).split(separator: "\0").map(String.init)
    }

    /// The patch of the files to merge, `nil` if there is none. git writes it itself, so that no byte changes.
    private func withPatch<Result>(
        of plan: BringPlan, base: String, _ work: (URL?) async throws -> Result
    ) async throws -> Result {
        guard !plan.mergedFiles.isEmpty else { return try await work(nil) }
        let patch = FileManager.default.temporaryDirectory.appending(path: "runa-\(UUID()).patch")
        defer { try? FileManager.default.removeItem(at: patch) }
        try await git.read(
            [
                "--literal-pathspecs", "diff", "--binary", "--full-index", "--no-renames", "--no-ext-diff",
                "--no-textconv", "--no-color", "--src-prefix=a/", "--dst-prefix=b/", "--output=" + patch.path, base,
                "--",
            ] + plan.mergedFiles, in: plan.source.url)
        return try await work(patch)
    }

    private static func apply(_ patch: URL, check: Bool = false, reverse: Bool = false) -> [String] {
        ["apply", "--whitespace=nowarn"] + (check ? ["--check"] : []) + (reverse ? ["--reverse"] : [])
            + ["--", patch.path]
    }

    /// Makes the files in `target` the same as in `source`, also by removing them. Puts all back if one fails.
    private static func copy(_ files: [String], from source: URL, to target: URL) throws {
        let manager = FileManager.default
        let backup = manager.temporaryDirectory.appending(path: "runa-\(UUID())", directoryHint: .isDirectory)
        try manager.createDirectory(at: backup, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: backup) }
        var saved: [(file: URL, copy: URL)] = []
        var made: [URL] = []
        do {
            for (index, path) in files.enumerated() {
                let file = target.appending(path: path)
                if exists(path, in: target) {
                    let copy = backup.appending(path: String(index))
                    try manager.moveItem(at: file, to: copy)
                    saved.append((file, copy))
                }
                guard exists(path, in: source) else { continue }
                try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try manager.copyItem(at: source.appending(path: path), to: file)
                made.append(file)
            }
        } catch {
            for file in made { try? manager.removeItem(at: file) }
            for (file, copy) in saved { try? manager.moveItem(at: copy, to: file) }
            throw error
        }
    }

    private static func exists(_ path: String, in root: URL) -> Bool {
        // `lstat`, so that a broken link counts.
        (try? FileManager.default.attributesOfItem(atPath: root.appending(path: path).path)) != nil
    }

    private static func isSame(_ path: String, _ first: URL, _ second: URL) -> Bool {
        let (here, there) = (exists(path, in: first), exists(path, in: second))
        guard here, there else { return here == there }
        return FileManager.default.contentsEqual(
            atPath: first.appending(path: path).path, andPath: second.appending(path: path).path)
    }
}

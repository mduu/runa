import Foundation
import Platform

@testable import FeatureWorktrees

/// A clone with a remote, in a temporary folder.
final class WorktreeFixture: Sendable {
    let git = GitRunner()
    let base: URL
    let origin: URL
    let clone: URL
    let support: URL

    init() async throws {
        base = FileManager.default.temporaryDirectory
            .appending(path: "runa-trees-\(UUID())", directoryHint: .isDirectory)
        origin = base.appending(path: "origin.git", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: origin, withIntermediateDirectories: true)
        try await git.write(["init", "-q", "--bare", "-b", "main"], in: origin)
        try await git.write(["clone", "-q", "origin.git", "my repo"], in: base)
        clone = base.canonical.appending(path: "my repo", directoryHint: .isDirectory)
        support = base.canonical.appending(path: "support", directoryHint: .isDirectory)
        for (key, value) in [
            ("user.name", "Test"), ("user.email", "test@example.com"), ("commit.gpgsign", "false"),
            ("core.hooksPath", "/dev/null"),
        ] { try await git.write(["config", key, value], in: clone) }
        try write("*.local.md\n", ".gitignore", in: clone)
        try await commit("one\n", "a.md", in: clone)
        try await git.write(["push", "-q", "-u", "origin", "main"], in: clone)
    }

    func write(_ text: String, _ path: String, in root: URL) throws {
        try Data(text.utf8).write(to: root.appending(path: path))
    }

    func commit(_ text: String, _ path: String, in root: URL) async throws {
        try write(text, path, in: root)
        try await git.write(["add", "."], in: root)
        try await git.write(["commit", "-q", "-m", "Edit " + path], in: root)
    }

    @MainActor func model() -> WorktreesModel {
        let model = WorktreesModel(
            service: WorktreeService(directory: support.appending(path: "worktrees", directoryHint: .isDirectory)),
            directory: support)
        model.isInUse = { _ in false }
        return model
    }

    func exists(_ record: WorktreeRecord) -> Bool { FileManager.default.fileExists(atPath: record.path) }

    deinit { try? FileManager.default.removeItem(at: base) }
}

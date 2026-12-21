import Foundation
import Testing

@testable import FeatureWorktrees

struct GoneBranchesTests {
    @Test func neverOffersTheDefaultBranchOrOneInAWorktree() {
        let refs = "main\t[gone]\nold\t[gone]\ntheirs\t[gone]\nfix\t"
        let trees = "worktree /r\nbranch refs/heads/main\n\nworktree /t\nbranch refs/heads/theirs\n"
        #expect(GoneBranches.candidates(refs: refs, worktrees: trees, main: "main") == ["old"])
    }

    @Test func readsGitsLists() {
        let refs = "main\t\nfeature/a\t[gone]\nfix\t[ahead 1]\nold\t[gone]\nlocal\t"
        #expect(GoneBranches.gone(refs) == ["feature/a", "old"])
        let trees = "worktree /r\nHEAD 1\nbranch refs/heads/main\n\nworktree /t\nHEAD 2\nbranch refs/heads/old\n\n"
        #expect(GoneBranches.checkedOut(trees) == ["main", "old"])
    }
}

/// *Tidy up by itself*, with the real git in temporary repositories.
@MainActor
struct TidyUpTests {
    private let hour: TimeInterval = 60 * 60

    /// A branch with a commit, pushed and then deleted on the server, as a merge on the server does.
    private func goneBranch(_ name: String, merged: Bool, _ fixture: WorktreeFixture) async throws {
        try await fixture.git.write(["switch", "-q", "-c", name], in: fixture.clone)
        try await fixture.commit(name + "\n", name + ".md", in: fixture.clone)
        try await fixture.git.write(["push", "-q", "-u", "origin", name], in: fixture.clone)
        try await fixture.git.write(["switch", "-q", "main"], in: fixture.clone)
        if merged {
            try await fixture.git.write(["merge", "-q", "--no-edit", name], in: fixture.clone)
            try await fixture.git.write(["push", "-q"], in: fixture.clone)
        }
        try await fixture.git.write(["branch", "-q", "-D", name], in: fixture.origin)
    }

    @Test func removesOnlyWhatLosesNothing() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        model.tidiesByItself = { true }
        model.repositories = { [fixture.clone] }
        try await goneBranch("merged", merged: true, fixture)
        try await goneBranch("unmerged", merged: false, fixture)
        try await goneBranch("checked", merged: true, fixture)
        try await fixture.git.write(
            ["worktree", "add", "-q", "--", fixture.base.appending(path: "theirs").path, "checked"], in: fixture.clone)
        try await fixture.git.write(["fetch", "-q", "--prune"], in: fixture.clone)
        let finished = try #require(await model.create(for: "Done", from: fixture.clone, repository: fixture.clone))
        try await fixture.commit("d\n", "d.md", in: finished.url)
        try await fixture.git.write(["merge", "-q", "--no-edit", finished.branch], in: fixture.clone)
        try await fixture.git.write(["push", "-q"], in: fixture.clone)
        let kept = try #require(await model.create(for: "Kept", from: fixture.clone, repository: fixture.clone))
        model.keep([kept])

        // Used a moment ago: nothing of Runa's goes yet, but the merged branch does.
        await model.findFinished(isRequested: true)
        #expect(model.tidied == .init(worktrees: [], branches: ["merged (my repo)"]) && fixture.exists(finished))

        await model.findFinished(isRequested: true, now: .now.addingTimeInterval(30 * hour))
        #expect(model.tidied.worktrees == [finished.branch] && !fixture.exists(finished) && fixture.exists(kept))
        let branches = try await fixture.git.read(["branch", "--format=%(refname:short)"], in: fixture.clone)
        #expect(Set(branches.split(separator: "\n").map(String.init)) == ["main", "unmerged", "checked", kept.branch])
        model.dismissTidied()
        #expect(model.tidied.isEmpty)
    }

    @Test func asksFirstWhenItIsOff() async throws {
        let fixture = try await WorktreeFixture()
        let model = fixture.model()
        model.repositories = { [fixture.clone] }
        try await goneBranch("merged", merged: true, fixture)
        try await fixture.git.write(["fetch", "-q", "--prune"], in: fixture.clone)
        let empty = try #require(await model.create(for: "Empty", from: fixture.clone, repository: fixture.clone))
        await model.findFinished(isRequested: true, now: .now.addingTimeInterval(30 * hour))
        #expect(model.finished.map(\.branch) == [empty.branch] && fixture.exists(empty) && model.tidied.isEmpty)
        let branches = try await fixture.git.read(["branch", "--format=%(refname:short)"], in: fixture.clone)
        #expect(branches.contains("merged"))
    }
}

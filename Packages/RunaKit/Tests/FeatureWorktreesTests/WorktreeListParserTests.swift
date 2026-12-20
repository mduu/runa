import RunaCore
import Testing

@testable import FeatureWorktrees

struct WorktreeListParserTests {
    @Test func readsMainLinkedDetachedAndStaleWorktrees() {
        let output = [
            "worktree /repo", "HEAD 111", "branch refs/heads/main", "",
            "worktree /trees/a b", "HEAD 222", "branch refs/heads/feature/export", "locked being used", "",
            "worktree /trees/old", "HEAD 333", "detached", "prunable gitdir file points to non-existent location", "",
            "",
        ].joined(separator: "\0")
        let worktrees = WorktreeListParser.parse(output)
        #expect(worktrees.map(\.url.path) == ["/repo", "/trees/a b", "/trees/old"])
        #expect(worktrees.map(\.branch) == ["main", "feature/export", nil])
        #expect(worktrees.map(\.isMain) == [true, false, false])
        #expect(worktrees.map(\.isLocked) == [false, true, false])
        #expect(worktrees.map(\.isStale) == [false, false, true])
        #expect(worktrees[2].displayName == "old")
    }

    @Test func skipsABareRepository() {
        let output = ["worktree /repo.git", "bare", "", "worktree /trees/a", "HEAD 1", "branch refs/heads/a", "", ""]
            .joined(separator: "\0")
        #expect(WorktreeListParser.parse(output).map(\.url.path) == ["/trees/a"])
    }
}

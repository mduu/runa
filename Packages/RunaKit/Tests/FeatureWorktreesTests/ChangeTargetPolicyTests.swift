import Testing

@testable import FeatureWorktrees

/// Every row of the table in specs/architecture.md §10.3.
struct ChangeTargetPolicyTests {
    typealias Situation = ChangeSituation

    @Test(arguments: [
        (Situation(origin: .typing, place: .defaultBranch, hasSession: true), ChangeTarget.here),
        (Situation(origin: .writingTool, place: .defaultBranch, preference: .alwaysWorktree), .here),
        (Situation(origin: .typing, place: .defaultBranch, isProtected: true), .newWorktree),
        (Situation(origin: .typing, place: .defaultBranch, concernedFilesChanged: true, isProtected: true), .here),
        (Situation(origin: .typing, place: .featureBranch, isProtected: true), .here),
        (Situation(origin: .typing, place: .linkedWorktree, isProtected: true), .here),
        (Situation(origin: .writingTool, place: .defaultBranch, isProtected: true), .here),
        (
            Situation(
                origin: .order, place: .defaultBranch, touchesOnlyOpenDocument: true, preference: .alwaysHere,
                isProtected: true), .newWorktree
        ),
        (
            Situation(origin: .order, place: .defaultBranch, concernedFilesChanged: true, isProtected: true),
            .ask(.concernedFiles)
        ),
        (Situation(origin: .order, place: .linkedWorktree), .here),
        (Situation(origin: .order, place: .linkedWorktree, concernedFilesChanged: true), .here),
        (Situation(origin: .order, place: .linkedWorktree, hasSession: true), .ask(.session)),
        (Situation(origin: .order, place: .featureBranch), .here),
        (Situation(origin: .order, place: .featureBranch, otherFilesChanged: true), .ask(.otherFiles)),
        (Situation(origin: .order, place: .defaultBranch), .newWorktree),
        (Situation(origin: .order, place: .defaultBranch, touchesOnlyOpenDocument: true), .here),
        (Situation(origin: .order, place: .defaultBranch, otherFilesChanged: true), .newWorktree),
        (Situation(origin: .order, place: .featureBranch, hasSession: true), .newWorktree),
        (
            Situation(origin: .order, place: .defaultBranch, touchesOnlyOpenDocument: true, hasSession: true),
            .newWorktree
        ),
        (Situation(origin: .order, place: .defaultBranch, concernedFilesChanged: true), .ask(.concernedFiles)),
        (
            Situation(origin: .order, place: .featureBranch, hasSession: true, concernedFilesChanged: true),
            .ask(.concernedFiles)
        ),
        (Situation(origin: .order, place: .detached), .ask(.detached)),
        (Situation(origin: .order, place: .plainFolder, hasSession: true, preference: .alwaysWorktree), .here),
        (Situation(origin: .order, place: .featureBranch, preference: .alwaysWorktree), .newWorktree),
        (Situation(origin: .order, place: .defaultBranch, preference: .alwaysHere), .here),
        (Situation(origin: .order, place: .defaultBranch, hasSession: true, preference: .alwaysHere), .ask(.session)),
    ])
    func decides(situation: Situation, target: ChangeTarget) {
        #expect(ChangeTargetPolicy.decide(situation) == target)
    }
}

struct BranchSlugTests {
    @Test(arguments: [
        ("Export spec", "export-spec"), ("  Übersicht für Änderungen! ", "ubersicht-fur-anderungen"),
        ("../../etc --force", "etc-force"), ("🙂", "change"), ("", "change"),
        (
            "Write a spec for the export of documents as PDF and HTML",
            "write-a-spec-for-the-export-of-documents"
        ),
        (String(repeating: "x", count: 60), String(repeating: "x", count: 40)),
    ])
    func makesAShortName(text: String, slug: String) {
        #expect(BranchSlug.make(text) == slug)
    }
}

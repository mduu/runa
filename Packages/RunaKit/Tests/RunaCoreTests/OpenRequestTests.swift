import Foundation
import Testing

@testable import RunaCore

@Suite struct OpenRequestTests {
    private func request(_ text: String) -> OpenRequest? { URL(string: text).flatMap(OpenRequest.init) }

    @Test func aFileURLOpensTheFile() {
        let file = URL(fileURLWithPath: "/tmp/specs/ux.md")
        #expect(OpenRequest(file) == OpenRequest(file: file))
    }

    @Test func theCommandNamesAFileAndALine() {
        #expect(
            request("runa://open?path=/tmp/specs/ux.md&line=120")
                == OpenRequest(file: URL(fileURLWithPath: "/tmp/specs/ux.md"), line: 120, isFromURL: true))
    }

    @Test func theCommandNamesAHeading() {
        #expect(
            request("runa://open?path=/tmp/a.md&heading=the-layout")
                == OpenRequest(file: URL(fileURLWithPath: "/tmp/a.md"), heading: "the-layout", isFromURL: true))
    }

    /// The `runa` command encodes each byte of the path.
    @Test func eachByteOfThePathCanBeEncoded() {
        #expect(
            request("runa://open?path=%2F%74%6D%70%2F%61%20%26%20%C3%A4%2E%6D%64")?.file
                == URL(fileURLWithPath: "/tmp/a & ä.md"))
    }

    @Test func aLineThatIsNoPositiveNumberIsIgnored() {
        #expect(request("runa://open?path=/tmp/a.md&line=0")?.line == nil)
        #expect(request("runa://open?path=/tmp/a.md&line=x")?.line == nil)
    }

    @Test(arguments: [
        "runa://open", "runa://open?line=3", "runa://open?path=relative.md", "runa://order?path=/tmp/a.md",
        "https://example.com/a.md",
    ])
    func otherURLsGiveNothing(_ text: String) {
        #expect(request(text) == nil)
    }

    // MARK: The folder that Runa adds

    private func root(_ path: String, git: Set<String>) -> String {
        FolderToAdd.root(of: URL(fileURLWithPath: path)) { git.contains($0.path) }.path
    }

    @Test(arguments: [
        ("/work/repo", "/work/repo"),
        ("/work/repo/specs", "/work/repo"),
        ("/work/repo/specs/deep/er", "/work/repo"),
        ("/work/repo/vendor/other", "/work/repo/vendor/other"),
        ("/work/repo/vendor/other/docs", "/work/repo/vendor/other"),
        ("/work/plain/notes", "/work/plain/notes"),
        ("/", "/"),
    ])
    func aFolderInARepositoryStandsForTheRepository(_ folder: String, _ expected: String) {
        #expect(root(folder, git: ["/work/repo", "/work/repo/vendor/other"]) == expected)
    }

    @Test(arguments: [
        (String?.none, "/work/trees/feature"),
        ("gitdir: /work/repo/.git/worktrees/feature\n", "/work/repo"),
        ("gitdir: ../../repo/.git/worktrees/feature", "/work/repo"),
        ("gitdir: /work/repo/.git/modules/feature\n", "/work/trees/feature"),
        ("gitdir: /work/elsewhere\n", "/work/trees/feature"),
        ("no git file\n", "/work/trees/feature"),
    ])
    func aLinkedWorktreeStandsForItsMainWorktree(_ gitFile: String?, _ expected: String) {
        let root = URL(fileURLWithPath: "/work/trees/feature", isDirectory: true)
        #expect(FolderToAdd.mainWorktree(of: root, gitFile: gitFile).path == expected)
    }

    @Test func onlyAKnownFolderOrWorktreeNeedsNoQuestion() {
        let known = [
            URL(fileURLWithPath: "/work/repo"), URL(fileURLWithPath: "/work/trees/feature", isDirectory: true),
        ]
        #expect(!FolderToAdd.isNew(URL(fileURLWithPath: "/work/repo", isDirectory: true), known: known))
        #expect(!FolderToAdd.isNew(URL(fileURLWithPath: "/work/trees/feature"), known: known))
        #expect(FolderToAdd.isNew(URL(fileURLWithPath: "/work/repo/vendor/other"), known: known))
        #expect(FolderToAdd.isNew(URL(fileURLWithPath: "/work"), known: known))
        #expect(FolderToAdd.isNew(URL(fileURLWithPath: "/work/repo"), known: []))
    }
}

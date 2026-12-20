import Foundation
import RunaCore
import Testing

@testable import FeatureEditor

/// Product rule 1: load then save writes the same bytes.
struct RoundTripTests {
    static let repository = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    @Test(arguments: [
        "", "\n", "no final newline", "a\r\nb\r\n", "a\r\nb\nc\r", "trailing  \n\ttab\n", "\u{FEFF}# BOM\r\n",
        "---\nname: x\n---\n# T\n", "| a | b |\n|:-|--:|\n| 1|2 |\n", "* a\n  - b\n 1) c\n", "```mermaid\nA-->B\n```",
        "<p align=\"center\">\n</p>\n", "e\u{301} \u{E9} 👷‍♂️\n", "[[Name|alias]] ![[x|id|300]]\n",
    ])
    func keepsEveryByte(text: String) throws {
        let data = Data(text.utf8)
        let file = try #require(TextFile(data))
        #expect(file.data(for: file.text) == data)
        let parts = Frontmatter(file.text)
        #expect(Data((parts.block + parts.body).utf8) == Data(file.text.utf8))
    }

    @Test func keepsEveryMarkdownFileOfTheRepository() throws {
        let files = try #require(FileManager.default.enumerator(at: Self.repository, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }
            .filter { $0.pathExtension == "md" && !$0.path.contains("/.build/") }
        #expect(files.count > 5)
        for url in files {
            let data = try Data(contentsOf: url)
            let file = try #require(TextFile(data))
            #expect(file.data(for: file.text) == data, "\(url.lastPathComponent)")
        }
    }

    @Test func aTypedLineBreakUsesTheLineEndingOfTheFile() throws {
        let file = try #require(TextFile(Data("a\r\nb\r\n".utf8)))
        #expect(file.data(for: "a\nnew\nb\n") == Data("a\r\nnew\r\nb\r\n".utf8))
    }

    @Test func refusesOtherEncodings() {
        #expect(TextFile(Data([0x41, 0xE9, 0x42])) == nil)
    }
}

struct FrontmatterTests {
    @Test func splitsOnlyARealBlock() {
        #expect(Frontmatter("---\na: 1\n---\nText").block == "---\na: 1\n---\n")
        #expect(Frontmatter("---\na: 1\n---").body == "")
        #expect(Frontmatter("---\nno end").block == "")
        #expect(Frontmatter("Text\n---\n").block == "")
        #expect(Frontmatter("---\na: 1\nb: 2\n---\n").content == "a: 1\nb: 2")
    }
}

struct OutlineTests {
    @Test func findsHeadingsOutsideCodeAndFrontmatter() {
        let text =
            "---\n# no: heading\n---\n# One `code`\n```\n# no\n```\n## Two ##\n~~~~\n~~~\n# no\n~~~~\n#no\n### Two\n"
        let items = Outline.items(in: text)
        #expect(items.map(\.title) == ["One code", "Two", "Two"])
        #expect(items.map(\.level) == [1, 2, 3])
        #expect(items.map(\.anchor) == ["one-code", "two", "two-1"])
        #expect((text as NSString).substring(with: items[0].range) == "# One `code`\n")
    }

    @Test func anchorsMatchGitHub() {
        #expect(Outline.anchor(for: "6.3 Editor engine") == "63-editor-engine")
    }
}

struct MarkdownLinkTests {
    private let document = DocumentID(root: URL(fileURLWithPath: "/repo"), path: "specs/ux.md")

    @Test func findsTheLinkAtAPosition() {
        let text = "See [`architecture.md`](architecture.md) and `[no](x.md)` or https://example.com."
        func target(_ needle: String) -> String? {
            MarkdownLink.target(at: (text as NSString).range(of: needle).location + 1, in: text)
        }
        #expect(target("architecture.md`") == "architecture.md")
        #expect(target("no]") == nil)
        #expect(target("See") == nil)
        #expect(target("https") == "https://example.com.")
    }

    @Test func resolvesTargets() {
        #expect(
            MarkdownLink.resolve("../README.md#status", from: document)
                == .file(URL(fileURLWithPath: "/repo/README.md"), heading: "status"))
        #expect(
            MarkdownLink.resolve("my%20file.md", from: document)
                == .file(URL(fileURLWithPath: "/repo/specs/my file.md"), heading: nil))
        #expect(MarkdownLink.resolve("#top", from: document) == .heading("top"))
        #expect(MarkdownLink.resolve("javascript:alert(1)", from: document) == .unsupported("javascript:alert(1)"))
        #expect(MarkdownLink.resolve("file:///etc/passwd", from: document) == .unsupported("file:///etc/passwd"))
    }

    @Test func imagesStayInsideTheFolder() {
        #expect(LocalImageProvider.url(for: "https://example.com/a.png", in: document) == nil)
        #expect(LocalImageProvider.url(for: "../../etc/secret.png", in: document) == nil)
    }
}

struct LineDiffTests {
    @Test func findsTheChangedLinesWithTheirPlaces() {
        func changed(_ old: String, _ new: String) -> [String] {
            let source = new + "\n"
            return LineDiff.changedLines(from: old, to: new).map { (source as NSString).substring(with: $0) }
        }
        #expect(changed("a\nb\nc", "a\nB 🚀\nnew\nc\nd") == ["B 🚀\nnew\n", "d\n"])
        #expect(changed("a\nb", "a").isEmpty && changed("a", "a").isEmpty)
        #expect(changed("", "x\n") == ["x\n"])
    }

    @Test func showsChangesWithContext() {
        let old = (1...10).map(String.init).joined(separator: "\n")
        let new = old.replacingOccurrences(of: "5", with: "five")
        #expect(LineDiff.text(from: old, to: new, context: 1) == "@@\n 4\n-5\n+five\n 6")
        #expect(LineDiff.text(from: old, to: old).isEmpty)
    }
}

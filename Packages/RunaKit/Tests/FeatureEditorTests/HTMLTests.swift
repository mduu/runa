import AppKit
import RunaCore
import SwiftUI
import Testing

@testable import FeatureEditor
@testable import MarkdownEngine

struct HTMLFragmentTests {
    @Test func readsTagsAttributesAndEntities() {
        #expect(
            HTMLFragment.parse("<p align=\"center\"><a href='x?a=1&amp;b=2'>A &lt; B</a><br/></p>") == [
                .element(
                    "p", attributes: ["align": "center"],
                    children: [
                        .element("a", attributes: ["href": "x?a=1&b=2"], children: [.text("A < B")]),
                        .element("br", attributes: [:], children: []),
                    ])
            ])
        #expect(HTMLFragment.decode("&#169;&#xA9;&nbsp;&unknown;") == "©©\u{A0}&unknown;")
    }

    @Test func staysCalmWithHalfOfABlock() {
        #expect(HTMLFragment.parse("</div>") == [])
        #expect(HTMLFragment.parse("<div>") == [.element("div", attributes: [:], children: [])])
        #expect(
            HTMLFragment.parse("<ul><li>a<li>b</ul>") == [
                .element(
                    "ul", attributes: [:],
                    children: [
                        .element("li", attributes: [:], children: [.text("a")]),
                        .element("li", attributes: [:], children: [.text("b")]),
                    ])
            ])
        #expect(HTMLFragment.parse("1 < 2") == [.text("1 "), .text("<"), .text(" 2")])
    }

    /// What Runa does not draw shows as its source.
    @Test(arguments: ["<script>x()</script>", "<iframe src=\"x\"></iframe>", "<form><input></form>", "<p><video></p>"])
    func refusesWhatItDoesNotDraw(html: String) {
        #expect(HTMLFragment.parse(html) == nil)
    }
}

struct HTMLBlockTests {
    private func blocks(_ text: String) -> [String] {
        BlockParser.computeBlocks(text).map { "\($0.kind)|" + (text as NSString).substring(with: $0.range) }
    }

    @Test func findsTheEndOfABlock() {
        #expect(blocks("<p>\n- a\n</p>\n\ntext\n") == ["table|<p>\n- a\n</p>\n", "blank|\n", "paragraph|text\n"])
        #expect(blocks("text\n<div>\nx\n") == ["paragraph|text\n", "table|<div>\nx\n"])
        #expect(blocks("<!-- a\n\nb -->\n# T\n") == ["table|<!-- a\n\nb -->\n", "heading|# T\n"])
        #expect(blocks("<a href=\"x\"><img src=\"y\"></a>\n<img src=\"z\">\n").count == 1)
    }

    /// Running text with tags stays Markdown.
    @Test(arguments: [
        "<a href=\"x\">Docs</a> and **more**\n", "<b>x</b>\n", "<https://example.com>\n", "a <div> b\n", "<!-- open\n",
        "<T> generic\n", "    <p>\n",
    ])
    func leavesTextAlone(text: String) {
        #expect(blocks(text) == ["paragraph|" + text])
    }

    /// Typing parses only a part of the document. The result must be the same as for the whole.
    @Test func typingGivesTheSameBlocksAsOpening() {
        let text =
            "intro\n\n<p align=\"center\">\n  <img src=\"a\">\n</p>\n\n- a\n- b\n\n<!-- one\n\ntwo -->\n\n# H\ntext\n"
        for position in 0...text.utf16.count {
            for (length, new) in [(1, ""), (0, "\n"), (0, "<"), (0, ">"), (0, "-"), (0, "<p>"), (2, "")] {
                guard position + length <= text.utf16.count else { continue }
                _ = BlockParser.parse(text)
                let edited = (text as NSString).replacingCharacters(
                    in: NSRange(location: position, length: length), with: new)
                #expect(BlockParser.parse(edited) == BlockParser.computeBlocks(edited), "\(position) \(length) \(new)")
            }
        }
    }
}

@MainActor
struct HTMLRendererTests {
    private struct Place {
        let root: URL
        var renderer: HTMLRenderer { HTMLRenderer(document: DocumentID(root: root, path: "README.md")) }

        init() throws {
            root = FileManager.default.temporaryDirectory.appending(path: "runa-html-\(UUID())").canonicalPlace
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }

        func picture(_ name: String, width: Int, height: Int) throws {
            let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(width)\" height=\"\(height)\"></svg>"
            try Data(svg.utf8).write(to: root.appending(path: name))
        }

        @MainActor func draw(_ html: String, width: CGFloat = 600) -> NSImage? {
            renderer.image(
                for: html, width: width, font: .systemFont(ofSize: 15),
                appearance: NSAppearance(named: .aqua) ?? NSApp.effectiveAppearance)
        }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    @Test func drawsACentredLinkedPicture() throws {
        let place = try Place()
        defer { place.remove() }
        try place.picture("badge.svg", width: 240, height: 80)
        let html =
            "<p align=\"center\">\n  <a href=\"https://x.ch\">\n    <img src=\"badge.svg\" width=\"120\">\n  </a>\n</p>"
        let image = try #require(place.draw(html))
        #expect(image.size.width == 600 && (40...60).contains(image.size.height))
        #expect(HTMLBlockLinks.of(image)?.target(at: NSPoint(x: 300, y: 20)) == "https://x.ch")
        #expect(HTMLBlockLinks.of(image)?.target(at: NSPoint(x: 100, y: 20)) == nil)
        let frame = try #require(HTMLBlockLinks.of(image)?.links.first?.frame)
        #expect(abs(frame.midX - 300) < 3 && abs(frame.width - 120) < 3)
    }

    @Test func scalesPicturesAndSeesANewFile() throws {
        let place = try Place()
        defer { place.remove() }
        try place.picture("wide.svg", width: 1600, height: 800)
        let html = "<img src=\"wide.svg?raw=true\" width=\"100%\">"
        #expect(abs((place.draw(html)?.size.height ?? 0) - 300) < 12)
        #expect(abs((place.draw("<img src=\"wide.svg\" width=\"50%\">")?.size.height ?? 0) - 150) < 12)
        try place.picture("wide.svg", width: 1600, height: 400)
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(5)],
            ofItemAtPath: place.root.appending(path: "wide.svg").path)
        #expect(abs((place.draw(html)?.size.height ?? 0) - 150) < 12)
    }

    @Test func neverLoadsFromTheWebOrOutsideTheFolder() throws {
        let place = try Place()
        defer { place.remove() }
        for source in ["https://img.shields.io/x.svg", "../../../etc/hosts", "gone.png"] {
            let image = try #require(place.draw("<img src=\"\(source)\" alt=\"License\">"))
            #expect(image.size.height < 40)
        }
        #expect(place.draw("<script>x</script>") == nil)
    }

    @Test func drawsTextTablesAndLists() throws {
        let place = try Place()
        defer { place.remove() }
        let one = try #require(place.draw("<p>One</p>")).size.height
        let three = try #require(place.draw("<p>One<br>Two<br>Three</p>")).size.height
        #expect(three > one * 2.5)
        let table = try #require(
            place.draw("<table><tr><th>A</th><th>B</th></tr><tr><td><a href=\"u\">x</a></td><td>y</td></tr></table>"))
        #expect(table.size.height > one * 2 && HTMLBlockLinks.of(table)?.links.count == 1)
        #expect(try #require(place.draw("<ul><li>a</li><li>b</li></ul>")).size.height > one * 1.8)
        #expect(try #require(place.draw("</div>")).size.height <= one)
    }
}

extension URL {
    fileprivate var canonicalPlace: URL { resolvingSymlinksInPath() }
}

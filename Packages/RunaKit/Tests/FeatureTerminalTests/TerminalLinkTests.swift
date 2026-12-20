import Foundation
@preconcurrency import SwiftTerm
import Testing

@testable import FeatureTerminal

struct TerminalLinkTests {
    private static let files: Set<String> = [
        "/r/specs/ux.md", "/r/sub/a.md", "/s/README.md", "/r/odd:7", "/r/My File.md",
    ]

    struct Sample: Sendable {
        let text: String
        let path: String
        var line: Int?
    }

    @Test(arguments: [
        Sample(text: "specs/ux.md", path: "/r/specs/ux.md"),
        Sample(text: "./specs/../specs/ux.md:12", path: "/r/specs/ux.md", line: 12),
        Sample(text: "specs/ux.md:12:3", path: "/r/specs/ux.md", line: 12),
        Sample(text: "specs/ux.md:12:", path: "/r/specs/ux.md", line: 12),
        Sample(text: "b/specs/ux.md", path: "/r/specs/ux.md"),
        Sample(text: "/r/sub/a.md", path: "/r/sub/a.md"),
        Sample(text: "README.md", path: "/s/README.md"),
        Sample(text: "odd:7", path: "/r/odd:7"),
        Sample(text: "file:///r/My%20File.md", path: "/r/My File.md"),
    ])
    func findsTheFile(_ sample: Sample) {
        let folders = [URL(fileURLWithPath: "/r"), URL(fileURLWithPath: "/s")]
        let link = TerminalLink.find(sample.text, in: folders) { Self.files.contains($0.path) }
        #expect(link?.file.path == sample.path && link?.line == sample.line)
    }

    @Test(arguments: ["gone.md", "https://example.com/a.md", "file://server/r/specs/ux.md", "", ":3", "x-app://run"])
    func ignoresEverythingElse(text: String) {
        #expect(TerminalLink.find(text, in: [URL(fileURLWithPath: "/r")]) { Self.files.contains($0.path) } == nil)
    }

    /// The terminal finds the links. This checks what git and agents print.
    @Test(arguments: [("see specs/ux.md:12 for", "specs/ux.md:12"), ("--- a/specs/ux.md", "a/specs/ux.md")])
    func theTerminalOffersPathsAsLinks(line: String, link: String) {
        let screen = HeadlessTerminal { _ in }
        screen.terminal.feed(text: line)
        let column = (line as NSString).range(of: link).location + 2
        let found = screen.terminal.link(at: .buffer(Position(col: column, row: 0)), mode: .explicitAndImplicit)
        #expect(found == link)
    }

    @Test func readsABareNameAtTheMouse() {
        let line = "modified:   README.md, (notes.md:12). specs/ux.md"
        func name(_ part: String) -> String? {
            TerminalLink.name(in: line, at: (line as NSString).range(of: part).location)
        }
        #expect(name("ADME") == "README.md" && name("notes") == "notes.md:12" && name("12") == "notes.md:12")
        // The terminal finds a path itself.
        #expect(name("ux.md") == nil)
        #expect(TerminalLink.name(in: line, at: 10) == nil && TerminalLink.name(in: line, at: 500) == nil)
    }
}

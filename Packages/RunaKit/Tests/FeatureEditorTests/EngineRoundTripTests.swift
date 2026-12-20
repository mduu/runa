import AppKit
import Platform
import RunaCore
import SwiftUI
import Testing

@testable import FeatureEditor

/// Types into the real engine in a window and compares the bytes on disk (milestone M1a, check 1).
@MainActor
@Suite(.serialized)
struct EngineRoundTripTests {
    private static let samples = [
        "# Title\n\nA word here.\n\n* star list\n  - nested\n\n1. one\n1. one again\n7. seven\n\nlast",
        "---\nname: x\ndescription: y\n---\n# Title\n\nA word here.  \ntrailing\n\n| a|b |\n|--|:-:|\n| 1 |2|\n",
        "A word here.\r\nCRLF file\r\n\r\n- [ ] task\r\n",
        "\u{FEFF}A word here.\n\tTab\n\n```mermaid\nflowchart LR\n  A --> B\n```\n\n<p align=\"center\">\n</p>\n",
        "A word here with [[a link|alias]] and ![[image|id|300]].\n",
    ]

    private static var specs: [String] {
        ["README.md", "AGENTS.md", "specs/architecture.md", "specs/ux.md", "specs/roadmap.md"].compactMap {
            try? String(contentsOf: RoundTripTests.repository.appending(path: $0), encoding: .utf8)
        }
    }

    @Test func openingChangesNothingAndTypingChangesOnlyTheWord() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "runa-engine-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DocumentModel(autosaveDelay: .seconds(60))
        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 900, height: 700), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
            rootView: DocumentScreen(
                model: model, appearance: EditorAppearance(), openLink: { _ in }, blockOverlay: { _ in EmptyView() }))
        window.orderFrontRegardless()
        defer { window.close() }

        for (index, sample) in (Self.samples + Self.specs).enumerated() {
            let id = DocumentID(root: root, path: "\(index).md")
            let original = Data(sample.utf8)
            try original.write(to: id.url)
            await model.open(id)
            let view = try await engineView(in: window, showing: Frontmatter(model.text).body)
            await model.flush()
            #expect(try Data(contentsOf: id.url) == original, "opening sample \(index)")
            #expect(!model.isDirty)

            // Insert into the first word of the first plain line.
            let text = view.string as NSString
            let word = text.range(of: #"(?<=\w)\w"#, options: .regularExpression)
            view.setSelectedRange(NSRange(location: word.location, length: 0))
            view.insertText("Q", replacementRange: NSRange(location: word.location, length: 0))
            await model.flush()
            let edited = try Data(contentsOf: id.url)
            #expect(edited.count == original.count + 1, "typing in sample \(index)")
            let position = zip(edited, original).prefix { $0 == $1 }.count
            #expect(edited[position] == UInt8(ascii: "Q"), "typing in sample \(index)")
            #expect(edited.prefix(position) + edited.dropFirst(position + 1) == original, "typing in sample \(index)")
        }
    }

    private func engineView(in window: NSWindow, showing body: String) async throws -> NSTextView {
        func find(_ view: NSView) -> NSTextView? {
            if EngineTextView.isEngineView(view) { return view as? NSTextView }
            return view.subviews.lazy.compactMap(find).first
        }
        let start = String(body.prefix(12))
        for _ in 0..<200 {
            if let content = window.contentView, let view = find(content), view.string.hasPrefix(start) { return view }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw CocoaError(.fileReadUnknown)
    }
}

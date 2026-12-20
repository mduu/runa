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
        "<p align=\"center\">\n  <img src=\"x.png\">\n</p>\n\nA word <kbd>K</kbd> here<br>\n<a href=\"u\">link</a>\n\n<!-- a\n\nb -->\n",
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
        let window = window(for: model)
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

    /// Types and pastes like a user. Each key arrives on its own.
    @Test(arguments: [
        ("x\n", "x", "a -> b <- c --> d <!-- note -->", "xa -> b <- c --> d <!-- note -->\n"),
        ("x\n", "x", " [[ -f a || -f b ]] (y) {z}", "x [[ -f a || -f b ]] (y) {z}\n"),
        ("```bash\nif [[ -f a || -f b ]]; then\n```\n", "-f a", "b", "```bash\nif [[ -f ab || -f b ]]; then\n```\n"),
        (
            "| a | b |\n|---|---|\n| 1 | 2 |\n", "| 1 | 2 |", "\n| 3 | 4 |",
            "| a | b |\n|---|---|\n| 1 | 2 |\n| 3 | 4 |\n"
        ),
        ("- one\n", "one", "\ntwo", "- one\n- two\n"),
        ("$$x$$\n", "$$x$$", "y", "$$x$$y\n"),
        ("<p>\n  One\n</p>\n\nend\n", "One", " <b>x</b>\n", "<p>\n  One <b>x</b>\n\n</p>\n\nend\n"),
        ("text\n", "text", " <kbd>K</kbd><br>", "text <kbd>K</kbd><br>\n"),
    ])
    func typesWhatTheUserTypes(text: String, after: String, keys: String, expected: String) async throws {
        let result = try await edited(text) { view in
            let place = (view.string as NSString).range(of: after)
            view.setSelectedRange(NSRange(location: NSMaxRange(place), length: 0))
            for key in keys { view.insertText(String(key), replacementRange: view.selectedRange()) }
        }
        #expect(result == expected)
    }

    @Test func pastesWhatWasCopied() async throws {
        let pasteboard = NSPasteboard.general
        let saved = pasteboard.string(forType: .string)
        defer {
            pasteboard.clearContents()
            if let saved { pasteboard.setString(saved, forType: .string) }
        }
        let copied = "  - item\n\n\n\n    code • x\n"
        let result = try await edited("- a\nend\n") { view in
            pasteboard.clearContents()
            pasteboard.setString(copied, forType: .string)
            view.setSelectedRange(NSRange(location: 4, length: 0))
            view.paste(nil)
        }
        #expect(result == "- a\n" + copied + "end\n")
    }

    /// An agent changes the frontmatter, then the user types in the body.
    @Test func typingKeepsFrontmatterThatChangedOnDisk() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DocumentModel(autosaveDelay: .seconds(60))
        let window = window(for: model)
        defer { window.close() }
        let id = DocumentID(root: root, path: "a.md")
        try Data("---\nd: old\n---\nBody\n".utf8).write(to: id.url)
        await model.open(id)
        _ = try await engineView(in: window, showing: "Body")
        try Data("---\nd: new\n---\nText\n".utf8).write(to: id.url)
        await model.checkDisk()
        let view = try await engineView(in: window, showing: "Text")
        view.insertText("Q", replacementRange: NSRange(location: 4, length: 0))
        await model.flush()
        #expect(try String(contentsOf: id.url, encoding: .utf8) == "---\nd: new\n---\nTextQ\n")
    }

    /// Frontmatter that the user types in the live preview stays in the file.
    @Test func typedFrontmatterIsKept() async throws {
        let result = try await edited("Body\n") { view in
            view.setSelectedRange(NSRange(location: 0, length: 0))
            for key in "---\nname: x\n---\nAB" { view.insertText(String(key), replacementRange: view.selectedRange()) }
        }
        #expect(result == "---\nname: x\n---\nABBody\n")
    }

    /// A writing tool replaces a part in one step, and one undo brings the text back.
    @Test(arguments: [DocumentModel.Mode.live, .source])
    func replacesASectionExactly(mode: DocumentModel.Mode) async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DocumentModel(mode: mode, autosaveDelay: .seconds(60))
        let window = window(for: model)
        defer { window.close() }
        let text = "---\nn: 1\n---\n# A\n\n- one -> two\n\n## B\n\nold\n\n# C\n"
        let id = DocumentID(root: root, path: "a.md")
        try Data(text.utf8).write(to: id.url)
        await model.open(id)
        let view = try await textView(in: window, mode: mode, showing: mode == .live ? "# A" : text)
        view.setSelectedRange((view.string as NSString).range(of: "one"))
        #expect(model.selection()?.text == "one")
        view.setSelectedRange(NSRange(location: (view.string as NSString).range(of: "old").location, length: 0))
        let section = try #require(model.selectionOrSection())
        #expect(section.text == "## B\n\nold\n\n")
        let new = "## B\n\n- a -> b\n- [[x|y]]\n\n| a |\n|---|\n"
        #expect(await model.replace(section, with: new))
        await model.flush()
        #expect(
            try String(contentsOf: id.url, encoding: .utf8) == text.replacingOccurrences(of: section.text, with: new))
        #expect(await !model.replace(section, with: "x"))
        view.undoManager?.undo()
        await model.flush()
        #expect(try String(contentsOf: id.url, encoding: .utf8) == text)
        view.undoManager?.redo()
        await model.flush()
        #expect(
            try String(contentsOf: id.url, encoding: .utf8) == text.replacingOccurrences(of: section.text, with: new))
    }

    /// AppKit does not report an undo. The file must still follow the screen.
    @Test(arguments: [DocumentModel.Mode.live, .source])
    func undoAndRedoOfTypingReachTheFile(mode: DocumentModel.Mode) async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DocumentModel(mode: mode, autosaveDelay: .seconds(60))
        let window = window(for: model)
        defer { window.close() }
        let id = DocumentID(root: root, path: "a.md")
        try Data("One word\n".utf8).write(to: id.url)
        await model.open(id)
        let view = try await textView(in: window, mode: mode, showing: "One word")
        view.insertText("Q", replacementRange: NSRange(location: 3, length: 0))
        await model.flush()
        #expect(try String(contentsOf: id.url, encoding: .utf8) == "OneQ word\n")
        view.undoManager?.undo()
        await model.flush()
        #expect(try String(contentsOf: id.url, encoding: .utf8) == "One word\n")
        view.undoManager?.redo()
        await model.flush()
        #expect(try String(contentsOf: id.url, encoding: .utf8) == "OneQ word\n")
    }

    /// Two windows show the same text. A command must reach only its own document.
    @Test(arguments: [DocumentModel.Mode.live, .source])
    func aCommandReachesOnlyItsOwnWindow(mode: DocumentModel.Mode) async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let models = [0, 1].map { _ in DocumentModel(mode: mode, autosaveDelay: .seconds(60)) }
        let windows = models.map(window)
        defer { for window in windows { window.close() } }
        var views: [NSTextView] = []
        for (index, model) in models.enumerated() {
            let id = DocumentID(root: root, path: "\(index).md")
            try Data("One word\n".utf8).write(to: id.url)
            await model.open(id)
            views.append(try await textView(in: windows[index], mode: mode, showing: "One word"))
        }
        for view in views { view.setSelectedRange(NSRange(location: 0, length: 3)) }
        views[0].setSelectedRange(NSRange(location: 4, length: 4))
        #expect(models.map { $0.selection()?.text } == ["word", "One"])

        let part = try #require(models[1].selection())
        #expect(await models[1].replace(part, with: "Two"))
        if mode == .live {
            views[1].setSelectedRange(NSRange(location: 0, length: 3))
            models[1].bold()
        }
        for model in models { await model.flush() }
        let files = try [0, 1].map { try String(contentsOf: root.appending(path: "\($0).md"), encoding: .utf8) }
        #expect(files == ["One word\n", mode == .live ? "**Two** word\n" : "Two word\n"])
    }

    private func textView(
        in window: NSWindow, mode: DocumentModel.Mode, showing text: String
    ) async throws -> NSTextView {
        if mode == .live { return try await engineView(in: window, showing: text) }
        func find(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView, text.delegate is SourceEditor.Coordinator { return text }
            return view.subviews.lazy.compactMap(find).first
        }
        for _ in 0..<200 {
            if let view = window.contentView.flatMap(find), view.string.hasPrefix(text) { return view }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw CocoaError(.fileReadUnknown)
    }

    /// Opens a text, lets `change` edit it key by key and returns the file.
    private func edited(_ text: String, _ change: (NSTextView) -> Void) async throws -> String {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DocumentModel(autosaveDelay: .seconds(60))
        let window = window(for: model)
        defer { window.close() }
        let id = DocumentID(root: root, path: "a.md")
        try Data(text.utf8).write(to: id.url)
        await model.open(id)
        change(try await engineView(in: window, showing: text))
        await model.flush()
        return try String(contentsOf: id.url, encoding: .utf8)
    }

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(
            path: "runa-engine-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func window(for model: DocumentModel) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: -4000, y: -4000, width: 900, height: 700), styleMask: [.titled], backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        let content = NSHostingView(
            rootView: DocumentScreen(
                model: model, appearance: EditorAppearance(), openLink: { _ in }, blockOverlay: { _ in EmptyView() }))
        // Else the window shrinks to nothing before a document is open.
        content.sizingOptions = []
        window.contentView = content
        window.orderFrontRegardless()
        return window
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

extension EngineRoundTripTests {
    /// The bars stand beside the changed lines, also after typing above them, and go with the mark.
    @Test(arguments: [DocumentModel.Mode.live, .source])
    func marksTheLinesThatClaudeChanged(mode: DocumentModel.Mode) async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DocumentModel(mode: mode, autosaveDelay: .seconds(60))
        let window = window(for: model)
        defer { window.close() }
        let id = DocumentID(root: root, path: "a.md")
        try Data("---\nn: x\n---\nOne\n\nTwo new\n\nThree\n".utf8).write(to: id.url)
        await model.open(id)
        let view = try await textView(in: window, mode: mode, showing: mode == .live ? "One" : "---")
        model.textBeforeClaude = "---\nn: x\n---\nOne\n\nTwo\n\nThree\n"

        func bars() -> [NSRect] {
            func find(_ view: NSView) -> ChangeMarksView? {
                view as? ChangeMarksView ?? view.subviews.lazy.compactMap(find).first
            }
            return window.contentView.flatMap(find)?.bars() ?? []
        }
        func wait(_ check: () -> Bool) async throws {
            for _ in 0..<200 where !check() { try await Task.sleep(for: .milliseconds(20)) }
            #expect(check())
        }
        try await wait { bars().count == 1 }
        let first = try #require(bars().first)
        view.insertText("Zero\n\n", replacementRange: NSRange(location: mode == .live ? 0 : 13, length: 0))
        // The typed lines are different from the old text too.
        try await wait { bars().count == 2 && (bars().last?.minY ?? 0) > first.minY }
        model.textBeforeClaude = nil
        try await wait { bars().isEmpty }
    }

    /// A block of HTML shows as a picture, and as its source while the caret is in it. Tags in running text hide.
    @Test func showsHTMLAsAPageAndItsSourceAtTheCaret() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = DocumentModel(autosaveDelay: .seconds(60))
        let window = window(for: model)
        defer { window.close() }
        let id = DocumentID(root: root, path: "a.md")
        let text = "First\n\n<p align=\"center\">\n  <a href=\"b.md\">Docs</a>\n</p>\n\nPress <kbd>K</kbd> now\n"
        try Data(text.utf8).write(to: id.url)
        await model.open(id)
        let view = try await engineView(in: window, showing: "First")
        let storage = try #require(view.textStorage)
        func image() -> HTMLBlockLinks? {
            var found: HTMLBlockLinks?
            let all = NSRange(location: 0, length: storage.length)
            storage.enumerateAttribute(.init("LatexRenderedImage"), in: all) { value, _, _ in
                found = found ?? (value as? NSImage).flatMap(HTMLBlockLinks.of)
            }
            return found
        }
        func font(at part: String) -> NSFont? {
            storage.attribute(.font, at: (text as NSString).range(of: part).location, effectiveRange: nil) as? NSFont
        }
        func wait(_ check: () -> Bool) async throws {
            for _ in 0..<150 where !check() { try await Task.sleep(for: .milliseconds(20)) }
            #expect(check())
        }
        view.setSelectedRange(NSRange(location: 0, length: 0))
        try await wait { image()?.links.map(\.target) == ["b.md"] }
        #expect((font(at: "<kbd>")?.pointSize ?? 9) < 1 && (font(at: "K</kbd>")?.isFixedPitch ?? false))

        // The place of the link on the screen.
        let layout = try #require(view.textLayoutManager)
        var frames: [CGRect] = []
        layout.ensureLayout(for: layout.documentRange)
        layout.enumerateTextLayoutFragments(from: layout.documentRange.location) {
            frames.append($0.layoutFragmentFrame)
            return true
        }
        let origin = view.textContainerOrigin
        let hits = frames.flatMap { frame in
            stride(from: 0, to: 720, by: 8).map { x in
                HTMLRenderer.link(at: NSPoint(x: origin.x + x, y: origin.y + frame.midY), in: view)
            }
        }
        #expect(hits.contains("b.md") && hits.contains(nil))

        view.setSelectedRange(NSRange(location: (text as NSString).range(of: "Docs").location, length: 0))
        try await wait { image() == nil && (font(at: "Docs")?.pointSize ?? 0) > 10 }
        await model.flush()
        #expect(try String(contentsOf: id.url, encoding: .utf8) == text)
    }
}

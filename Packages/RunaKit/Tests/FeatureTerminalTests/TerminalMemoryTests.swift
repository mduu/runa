import AppKit
import Foundation
import SwiftTerm
import Testing

@testable import FeatureTerminal

@MainActor
struct TerminalMemoryTests {
    private final class Host: TerminalProcessHosting {
        func terminate(_ id: TerminalSession.ID) {}
    }

    private let memory: URL
    private let folder: URL

    init() throws {
        memory = FileManager.default.temporaryDirectory.appending(
            path: "runa-terminal-\(UUID())", directoryHint: .isDirectory)
        folder = memory.appending(path: "it's", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func model(remembers: Bool = true) -> TerminalModel {
        TerminalModel(defaultDirectory: folder, host: Host(), memory: remembers ? memory : nil)
    }

    @Test func claudeTabsComeBackWithoutAProcess() throws {
        defer { try? FileManager.default.removeItem(at: memory) }
        let before = model()
        before.openTab(title: "Shell")
        before.openClaude(in: folder)
        let byHand = before.openTab(title: "zsh")
        before.updateTitle("✳ Claude Code", of: byHand)

        let after = model()
        #expect(after.sessions.map(\.title) == ["Claude · it's", "✳ Claude Code"] && !after.isPresented)
        #expect(after.sessions.allSatisfy { $0.isRestored && $0.hasExited && $0.command == nil })
        // The window of a single file knows nothing of them, and forgets its own.
        let other = model(remembers: false)
        #expect(other.sessions.isEmpty)
        other.openClaude(in: folder)
        #expect(model().sessions.count == 2)

        after.closeTab(after.sessions[1].id)
        #expect(model().sessions.map(\.title) == ["Claude · it's"])
    }

    @Test func continuesInTheSamePlace() throws {
        defer { try? FileManager.default.removeItem(at: memory) }
        model().openClaude(in: folder)
        let after = model()
        after.openTab(title: "Shell")
        after.resume(after.sessions[0].id)
        let session = try #require(after.sessions.first)
        #expect(session.command?.hasSuffix("claude' --continue") == true && !session.isRestored && !session.hasExited)
        #expect(session.directory.path == folder.path && after.selectedID == session.id && after.isPresented)
        // A second click starts nothing more.
        after.resume(session.id)
        #expect(after.sessions.first?.id == session.id)

        let gone = model()
        try FileManager.default.removeItem(at: folder)
        gone.resume(gone.sessions[0].id)
        #expect(gone.errorMessage != nil && gone.sessions[0].isRestored)
    }

    @Test func tellsTheAppOnlyAboutTabsOutOfView() {
        defer { try? FileManager.default.removeItem(at: memory) }
        let model = model()
        var told: [Bool] = []
        model.onAttention = { told.append($1) }
        let first = model.openTab(title: "One")
        model.ringBell(first, appIsActive: true)
        #expect(told.isEmpty)
        model.ringBell(first, appIsActive: false)
        let second = model.openTab(title: "Two")
        model.ringBell(first, appIsActive: true)
        #expect(told == [false, true] && model.selectedID == second)
        model.isPresented = false
        model.reveal(first)
        #expect(model.selectedID == first && model.isPresented && model.selectedSession?.needsAttention == false)
    }

    @Test func findGoesToTheTerminalOnlyWithTheFocus() {
        defer { try? FileManager.default.removeItem(at: memory) }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 400), styleMask: [.titled], backing: .buffered,
            defer: true)
        window.isReleasedWhenClosed = false
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 640, height: 400))
        let text = NSTextView(frame: NSRect(x: 0, y: 240, width: 640, height: 160))
        let terminal = TerminalView(frame: NSRect(x: 0, y: 0, width: 640, height: 240))
        content.addSubview(text)
        content.addSubview(terminal)
        window.contentView = content
        window.makeFirstResponder(text)
        #expect(!TerminalFind.showIfFocused(in: window) && !TerminalFind.showIfFocused(in: nil))
        let views = terminal.subviews.count
        window.makeFirstResponder(terminal)
        #expect(TerminalFind.showIfFocused(in: window) && terminal.subviews.count > views)
    }
}

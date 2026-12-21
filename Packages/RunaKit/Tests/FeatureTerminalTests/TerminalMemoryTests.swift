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

    @Test func claudeTabsComeBackWithoutAProcess() async throws {
        defer { try? FileManager.default.removeItem(at: memory) }
        let before = model()
        before.openTab(title: "Shell")
        before.openClaude(in: folder)
        let byHand = before.openTab(title: "zsh", directory: memory)
        before.updateTitle("✳ Claude Code: the plan for the export", of: byHand)
        await before.finishSaving()

        let after = model()
        // Only Runa's own titles: a title from the terminal can tell what the work is about.
        #expect(after.sessions.map(\.title) == ["Claude · it's", "Claude · " + memory.lastPathComponent])
        #expect(!after.isPresented)
        #expect(after.sessions.allSatisfy { $0.isRestored && $0.hasExited && $0.command == nil })
        // The window of a single file knows nothing of them, and forgets its own.
        let other = model(remembers: false)
        #expect(other.sessions.isEmpty)
        other.openClaude(in: folder)
        await other.finishSaving()
        #expect(model().sessions.count == 2)

        after.closeTab(after.sessions[1].id)
        await after.finishSaving()
        #expect(model().sessions.map(\.title) == ["Claude · it's"])
    }

    @Test func continuesInTheSamePlace() async throws {
        defer { try? FileManager.default.removeItem(at: memory) }
        let before = model()
        before.openClaude(in: folder)
        await before.finishSaving()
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

    @Test(arguments: [
        ("✳ Claude Code", true), ("⠂ claude code", true), ("Claude Code", true),
        ("~/dev/claude-tools", false), ("vim CLAUDE.md", false), ("zsh", false),
    ])
    func knowsClaudeByItsTitle(title: String, isClaude: Bool) {
        #expect(TerminalModel.isClaudeTitle(title) == isClaude)
    }

    /// A tab from before the last start keeps no worktree in use, and goes when its folder goes.
    @Test func restoredTabsDoNotHoldAWorktree() async throws {
        defer { try? FileManager.default.removeItem(at: memory) }
        let worktree = folder.appending(path: "tree", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: worktree, withIntermediateDirectories: true)
        let before = model()
        before.openClaude(in: worktree)
        await before.finishSaving()
        let after = model()
        #expect(after.sessions(in: folder).count == 1)
        #expect(after.sessions(in: folder, running: true).isEmpty)
        after.forgetGoneFolders()
        #expect(after.sessions.count == 1)
        try FileManager.default.removeItem(at: worktree)
        after.forgetGoneFolders()
        #expect(after.sessions.isEmpty)
    }

    /// `--continue` would give two tabs the same conversation.
    @Test func twoTabsOfOneFolderLetTheUserPick() async throws {
        defer { try? FileManager.default.removeItem(at: memory) }
        let before = model()
        before.openClaude(in: folder)
        before.openClaude(in: folder)
        await before.finishSaving()
        let after = model()
        after.resume(after.sessions[0].id)
        let session = try #require(after.sessions.first)
        #expect(session.command?.hasSuffix("claude' --resume") == true)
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

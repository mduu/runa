import AppKit
import FeatureEditor
import FeatureTerminal
import SwiftUI

/// The menus. Shortcuts only repeat what is visible as a control.
struct RunaCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.appearance) private var appearance = AppearanceSetting.auto

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Runa") { model.windows.about() }
            Button("Check for Updates…") { model.checkForUpdates() }.disabled(model.updates.isWorking)
        }
        CommandGroup(replacing: .newItem) {
            Button("New File…") { model.requestNewFile() }
                .keyboardShortcut("n").disabled(file != nil || model.currentRoot == nil)
            Button("Open File…") { model.chooseFile() }.keyboardShortcut("o")
            Button("Add Folder…") { inMainWindow { model.chooseFolder() } }.keyboardShortcut(
                "o", modifiers: [.shift, .command])
            Button("Open Quickly…") { inMainWindow { model.isQuickOpenPresented.toggle() } }.keyboardShortcut("k")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Close") { NSApp.keyWindow?.performClose(nil) }.keyboardShortcut("w")
            Button("Save Now") { Task { await window.document.save() } }
                .keyboardShortcut("s").disabled(!window.document.isDirty)
            Button("Reveal in Finder") {
                if let url = window.document.document?.url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            .keyboardShortcut("r", modifiers: [.shift, .command]).disabled(!hasDocument)
        }
        CommandGroup(after: .textEditing) {
            Button("Find…") {
                if !TerminalFind.showIfFocused(), hasDocument { window.document.isFindPresented.toggle() }
            }
            .keyboardShortcut("f").disabled(!hasDocument && !window.terminal.isPresented)
            Button("Search in All Folders") { inMainWindow { model.search.isPresented.toggle() } }
                .keyboardShortcut("f", modifiers: [.shift, .command])
        }
        CommandGroup(replacing: .textFormatting) {
            Button("Bold") { window.document.bold() }.keyboardShortcut("b").disabled(!canFormat)
            Button("Italic") { window.document.italic() }.keyboardShortcut("i").disabled(!canFormat)
        }
        CommandGroup(before: .sidebar) {
            Button("Live Preview or Source") { window.document.mode = window.document.mode == .live ? .source : .live }
                .keyboardShortcut("/")
            Toggle("Lock", isOn: isLocked).keyboardShortcut(
                "l", modifiers: [.option, .command]
            )
            .disabled(!hasDocument)
            Toggle("Changes Since the Last Commit", isOn: showsChanges).keyboardShortcut(
                "d", modifiers: [.option, .command]
            )
            .disabled(!window.history.isAvailable)
            Button("History of the File") { window.showHistory() }.keyboardShortcut(
                "y", modifiers: [.option, .command]
            )
            .disabled(!window.history.isAvailable)
            Button("Outline") { window.isInspectorPresented.toggle() }
                .keyboardShortcut("0", modifiers: [.option, .command])
            Button("Terminal") { window.terminal.toggle() }.keyboardShortcut("`", modifiers: .control)
            Divider()
            Button("Larger Text") { setFontSize(fontSize + 1) }.keyboardShortcut("+")
            Button("Smaller Text") { setFontSize(fontSize - 1) }.keyboardShortcut("-")
            Button("Default Text Size") { setFontSize(AppSettings.defaultFontSize) }.keyboardShortcut("0")
            Picker("Appearance", selection: $appearance) {
                ForEach(AppearanceSetting.allCases) { Text($0.title).tag($0) }
            }
            .onChange(of: appearance) { _, value in value.apply() }
            Divider()
        }
        CommandMenu("Go") {
            Button("Back") { model.goBack() }.keyboardShortcut(.leftArrow, modifiers: [.control, .command])
                .disabled(file != nil || !model.canGoBack)
            Button("Forward") { model.goForward() }.keyboardShortcut(.rightArrow, modifiers: [.control, .command])
                .disabled(file != nil || !model.canGoForward)
        }
        CommandMenu("Repository") { repositoryItems }
        CommandMenu("Claude") {
            Button("Rewrite with Claude…") { window.askClaude() }.keyboardShortcut("j")
                .disabled(!model.chat.isInstalled || !hasDocument || window.document.isReadOnly)
            Button("Chat") { window.showChat() }.keyboardShortcut("j", modifiers: [.option, .command])
                .disabled(!model.chat.isInstalled)
            Button("Stop Claude") { model.chat.stop() }.disabled(model.chat.running == nil)
        }
    }

    @ViewBuilder private var repositoryItems: some View {
        let root = window.currentRoot
        // A single file is not in one of the repositories.
        let isOff = file != nil || model.gitRoot == nil
        let hasPlace = file == nil && model.currentPlace != nil
        Button("Commit…") { if let root { model.requestCommit(.init(url: root)) } }
            .keyboardShortcut("c", modifiers: [.option, .command]).disabled(isOff)
        Button("Pull") { if let root { Task { await model.git.pull(root) } } }
            .keyboardShortcut("x", modifiers: [.option, .command]).disabled(isOff)
        Button("Push") { if let root { Task { await model.git.push(root) } } }
            .keyboardShortcut("p", modifiers: [.option, .command]).disabled(isOff)
        if file == nil, let root { PullRequestButtonsInMenu(model: model, root: root) }
        Button("Check the Server for New Commits") { if let root { Task { await model.git.fetch(root) } } }
            .disabled(isOff)
        Button("Check All Servers") { model.fetchAll() }.disabled(model.git.running != nil)
        Button("Stop Git") { model.git.cancel() }.disabled(model.git.running == nil)
        Divider()
        Button("New Worktree…") { model.requestNewWorktree() }.disabled(!hasPlace)
        Button("Switch Worktree…") { model.isWorktreePickerPresented.toggle() }
            .keyboardShortcut("w", modifiers: [.option, .command]).disabled(!hasPlace)
        Button("Show the Main Working Copy") { model.backToMain() }.disabled(
            file != nil || model.mainWorktree == nil)
        Button("Copy Changes to the Main Working Copy…") { model.requestBring() }
            .disabled(file != nil || model.mainWorktree == nil)
        Button("Remove Worktree…") {
            if let place = model.currentPlace { model.requestRemoval(of: place.worktree, in: place.folder) }
        }
        .disabled(!hasPlace || model.currentPlace?.worktree.isMain != false)
        Divider()
        Button("New Terminal Tab") { if let root { window.terminal.openTab(directory: root) } }
            .keyboardShortcut("`", modifiers: [.control, .shift]).disabled(root == nil)
        Button("Open in Claude Code") { if let root { window.terminal.openClaude(in: root) } }.disabled(root == nil)
    }

    private var file: FileWindowModel? { model.frontFile }

    /// The window that the commands are for.
    private var window: any DocumentWindow { file ?? model }

    /// Shows the main window first, when the window of a file is in front.
    private func inMainWindow(_ action: () -> Void) {
        if file != nil { openWindow(id: RunaApp.mainWindow) }
        action()
    }

    /// Looks for the window at the time of the click, not when the menu was made.
    private var isLocked: Binding<Bool> {
        Binding(get: { window.document.isLocked }, set: { window.document.isLocked = $0 })
    }

    private var showsChanges: Binding<Bool> {
        Binding(get: { window.showsChanges }, set: { window.showsChanges = $0 })
    }

    private var hasDocument: Bool { window.document.document != nil }
    private var canFormat: Bool { hasDocument && window.document.mode == .live && !window.document.isReadOnly }

    private func setFontSize(_ size: Double) {
        fontSize = min(max(size, AppSettings.fontSizes.lowerBound), AppSettings.fontSizes.upperBound)
    }
}

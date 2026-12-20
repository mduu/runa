import AppKit
import FeatureEditor
import SwiftUI

/// The menus. Shortcuts only repeat what is visible as a control.
struct RunaCommands: Commands {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppSettings.fontSize) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.appearance) private var appearance = AppearanceSetting.auto

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Runa") { openWindow(id: RunaApp.aboutWindow) }
        }
        CommandGroup(replacing: .newItem) {
            Button("New File…") { model.requestNewFile() }
                .keyboardShortcut("n").disabled(model.currentRoot == nil)
            Button("Add Folder…") { model.chooseFolder() }.keyboardShortcut("o", modifiers: [.shift, .command])
            Button("Open Quickly…") { model.isQuickOpenPresented.toggle() }.keyboardShortcut("k")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save Now") { Task { await model.document.save() } }
                .keyboardShortcut("s").disabled(!model.document.isDirty)
            Button("Reveal in Finder") {
                if let url = model.document.document?.url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
            .keyboardShortcut("r", modifiers: [.shift, .command]).disabled(!hasDocument)
        }
        CommandGroup(after: .textEditing) {
            Button("Find…") { model.document.isFindPresented.toggle() }.keyboardShortcut("f").disabled(!hasDocument)
            Button("Search in All Folders") { model.search.isPresented.toggle() }
                .keyboardShortcut("f", modifiers: [.shift, .command])
        }
        CommandGroup(replacing: .textFormatting) {
            Button("Bold") { EditorCommands.bold() }.keyboardShortcut("b").disabled(!canFormat)
            Button("Italic") { EditorCommands.italic() }.keyboardShortcut("i").disabled(!canFormat)
        }
        CommandGroup(before: .sidebar) {
            Button("Live Preview or Source") { model.document.mode = model.document.mode == .live ? .source : .live }
                .keyboardShortcut("/")
            Toggle("Lock", isOn: Bindable(model.document).isLocked).keyboardShortcut(
                "l", modifiers: [.option, .command]
            )
            .disabled(!hasDocument)
            Button("Outline") { model.isInspectorPresented.toggle() }
                .keyboardShortcut("0", modifiers: [.option, .command])
            Button("Terminal") { model.terminal.toggle() }.keyboardShortcut("`", modifiers: .control)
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
                .disabled(!model.canGoBack)
            Button("Forward") { model.goForward() }.keyboardShortcut(.rightArrow, modifiers: [.control, .command])
                .disabled(!model.canGoForward)
        }
        CommandMenu("Repository") { repositoryItems }
        CommandMenu("Claude") {
            Button("Ask Claude About the Text…") { model.askClaude() }.keyboardShortcut("j")
                .disabled(!model.chat.isInstalled || !hasDocument || model.document.isReadOnly)
            Button("Chat") { model.showChat() }.keyboardShortcut("j", modifiers: [.option, .command])
                .disabled(!model.chat.isInstalled)
            Button("Stop Claude") { model.chat.stop() }.disabled(model.chat.running == nil)
        }
    }

    @ViewBuilder private var repositoryItems: some View {
        let root = model.currentRoot
        let isOff = model.gitRoot == nil
        Button("Commit…") { if let root { model.commitRoot = .init(url: root) } }
            .keyboardShortcut("c", modifiers: [.option, .command]).disabled(isOff)
        Button("Pull") { if let root { Task { await model.git.pull(root) } } }
            .keyboardShortcut("x", modifiers: [.option, .command]).disabled(isOff)
        Button("Push") { if let root { Task { await model.git.push(root) } } }
            .keyboardShortcut("p", modifiers: [.option, .command]).disabled(isOff)
        Divider()
        Button("New Worktree…") { model.requestNewWorktree() }.disabled(model.currentPlace == nil)
        Button("Switch Worktree…") { model.isWorktreePickerPresented.toggle() }
            .keyboardShortcut("w", modifiers: [.option, .command]).disabled(model.currentPlace == nil)
        Button("Remove Worktree…") {
            if let place = model.currentPlace { model.requestRemoval(of: place.worktree, in: place.folder) }
        }
        .disabled(model.currentPlace?.worktree.isMain != false)
        Divider()
        Button("New Terminal Tab") { if let root { model.terminal.openTab(directory: root) } }
            .keyboardShortcut("`", modifiers: [.control, .shift]).disabled(root == nil)
        Button("Open in Claude Code") { if let root { model.terminal.openClaude(in: root) } }.disabled(root == nil)
    }

    private var hasDocument: Bool { model.document.document != nil }
    private var canFormat: Bool { hasDocument && model.document.mode == .live && !model.document.isReadOnly }

    private func setFontSize(_ size: Double) {
        fontSize = min(max(size, AppSettings.fontSizes.lowerBound), AppSettings.fontSizes.upperBound)
    }
}

import DesignSystem
import FeatureClaude
import FeatureEditor
import FeatureGit
import FeatureUpdates
import SwiftUI

/// The toolbar of the main window: where you are on the left, what you do on the right.
struct RootToolbar: ToolbarContent {
    let model: AppModel

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button("Back", systemImage: "chevron.left") { model.goBack() }
                .disabled(!model.canGoBack).help("Back (⌃⌘←)")
            Button("Forward", systemImage: "chevron.right") { model.goForward() }
                .disabled(!model.canGoForward).help("Forward (⌃⌘→)")
        }
        ToolbarItemGroup { DocumentModeControls(model: model) }
        ToolbarItemGroup { gitButtons }
        if let release = model.updates.pendingRelease, !model.updates.isCardPresented {
            ToolbarItem {
                Button("Update", systemImage: "arrow.down.circle") { model.updates.isCardPresented = true }
                    .help("Runa \(release.version.description) is available")
            }
        }
        ToolbarItemGroup { PanelControls(model: model) }
    }

    @ViewBuilder private var gitButtons: some View {
        if let root = model.currentRoot, let status = model.currentStatus {
            let isBlocked = model.gitRoot == nil
            Button {
                model.requestCommit(.init(url: root))
            } label: {
                CountLabel(
                    title: "Commit", symbol: "checkmark.circle", count: status.markdownChanges.count,
                    isRunning: model.git.running == .commit)
            }
            .disabled(isBlocked || status.changes.isEmpty)
            .help("Commit… (⌥⌘C)")
            Button {
                Task { await model.git.pull(root) }
            } label: {
                CountLabel(
                    title: "Pull", symbol: "arrow.down", count: status.behind, isRunning: model.git.running == .pull)
            }
            .disabled(isBlocked || status.upstream == nil)
            .help("Pull with rebase (⌥⌘X)")
            Button {
                Task { await model.git.push(root) }
            } label: {
                CountLabel(
                    title: "Push", symbol: "arrow.up", count: status.ahead, isRunning: model.git.running == .push)
            }
            .disabled(isBlocked || status.branch == nil || (status.upstream != nil && status.ahead == 0))
            .help(status.upstream == nil ? "Publish the branch (⌥⌘P)" : "Push (⌥⌘P)")
        }
    }
}

/// Live or source, the changes, and the lock.
struct DocumentModeControls: View {
    let model: any DocumentWindow

    private var document: DocumentModel { model.document }

    var body: some View {
        Picker("Mode", selection: Bindable(document).mode) {
            Text("Live").tag(DocumentModel.Mode.live)
            Text("Source").tag(DocumentModel.Mode.source)
        }
        .pickerStyle(.segmented)
        .help("Live preview or source (⌘/)")
        Toggle(
            "Changes", systemImage: "plus.forwardslash.minus",
            isOn: Binding(get: { model.showsChanges }, set: { model.showsChanges = $0 })
        )
        .disabled(!model.history.isAvailable)
        .help("Show the changes since the last commit (⌥⌘D)")
        Toggle(
            "Lock", systemImage: document.isLocked ? "lock.fill" : "lock.open",
            isOn: Bindable(document).isLocked
        )
        .disabled(document.document == nil)
        .help("Read-only (⌥⌘L)")
    }
}

/// The limits of Claude, Claude, the terminal and the inspector.
struct PanelControls: View {
    let model: any DocumentWindow

    var body: some View {
        if model.chat.isInstalled { ClaudeUsageButton(model: model.chat.usage) }
        ClaudeToolbarButton(model: model)
        Button("Terminal", systemImage: "terminal") { model.terminal.toggle() }.help("Terminal (⌃`)")
        Button("Outline", systemImage: "sidebar.right") { model.isInspectorPresented.toggle() }
            .help("Outline (⌥⌘0)")
    }
}

/// The button in the AI colours: a click opens the chat, the arrow the menu.
private struct ClaudeToolbarButton: View {
    let model: any DocumentWindow

    var body: some View {
        HStack(spacing: 0) {
            if model.chat.isInstalled {
                Button("Chat with Claude", systemImage: "sparkles") { model.showChat() }
                    .buttonStyle(.plain).labelStyle(.iconOnly)
                    .font(.system(size: 14, weight: .bold)).frame(width: 34, height: 26)
                    .contentShape(Rectangle())
                    .help("Chat with Claude (⌥⌘J)")
                Rectangle().fill(.white.opacity(0.45)).frame(width: 1, height: 14)
            }
            Menu {
                if model.chat.isInstalled {
                    Button("Rewrite with Claude… (⌘J)") { model.askClaude() }.disabled(!canWrite)
                    Divider()
                }
                Button("Open in Claude Code") { openClaude(withDocument: false) }
                Button("Open in Claude Code with This Document") { openClaude(withDocument: true) }
                    .disabled(model.document.document == nil)
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 22, height: 26).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .help("Writing tools and Claude Code")
        }
        .foregroundStyle(.white)
        .background(AIAccent.prominentFill, in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.18)) }
        .opacity(model.currentRoot == nil ? 0.5 : 1)
        .disabled(model.currentRoot == nil)
    }

    private var canWrite: Bool { model.document.document != nil && !model.document.isReadOnly }

    private func openClaude(withDocument: Bool) {
        guard let root = model.currentRoot else { return }
        model.terminal.openClaude(in: root, document: withDocument ? model.document.document?.path : nil)
    }
}

private struct CountLabel: View {
    let title: LocalizedStringKey
    let symbol: String
    /// Shown when there is something to do.
    let count: Int
    var isRunning = false
    private var hasCount: Bool { count >= 1 }

    var body: some View {
        HStack(spacing: 3) {
            // The symbol keeps its place, so that the toolbar does not move.
            Image(systemName: symbol).opacity(isRunning ? 0 : 1)
                .overlay { if isRunning { StepRing(size: 15) } }
            if hasCount { Text(verbatim: "\(count)").monospacedDigit() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(isRunning ? "Working" : hasCount ? "\(count)" : "")
    }
}

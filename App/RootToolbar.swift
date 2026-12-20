import FeatureEditor
import FeatureGit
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
        ToolbarItemGroup {
            Picker("Mode", selection: Bindable(model.document).mode) {
                Text("Live").tag(DocumentModel.Mode.live)
                Text("Source").tag(DocumentModel.Mode.source)
            }
            .pickerStyle(.segmented)
            .help("Live preview or source (⌘/)")
            Toggle(
                "Lock", systemImage: model.document.isLocked ? "lock.fill" : "lock.open",
                isOn: Bindable(model.document).isLocked
            )
            .disabled(model.document.document == nil)
            .help("Read-only (⌥⌘L)")
        }
        ToolbarItemGroup { gitButtons }
        ToolbarItemGroup {
            Menu("Claude Code", systemImage: "sparkles") {
                Button("Open in Claude Code") { openClaude(withDocument: false) }
                Button("Open in Claude Code with This Document") { openClaude(withDocument: true) }
                    .disabled(model.document.document == nil)
            }
            .disabled(model.currentRoot == nil)
            .help("Start Claude Code in a terminal tab")
            Button("Terminal", systemImage: "terminal") { model.terminal.toggle() }.help("Terminal (⌃`)")
            Button("Outline", systemImage: "sidebar.right") { model.isInspectorPresented.toggle() }
                .help("Outline (⌥⌘0)")
        }
    }

    @ViewBuilder private var gitButtons: some View {
        if let root = model.currentRoot, let status = model.currentStatus {
            let isBlocked = model.git.running != nil || status.operation != nil
            Button {
                model.commitRoot = .init(url: root)
            } label: {
                CountLabel(title: "Commit", symbol: "checkmark.circle", count: status.markdownChanges.count)
            }
            .disabled(isBlocked || status.changes.isEmpty)
            .help("Commit… (⌥⌘C)")
            Button {
                Task { await model.git.pull(root) }
            } label: {
                CountLabel(title: "Pull", symbol: "arrow.down", count: status.behind)
            }
            .disabled(isBlocked || status.upstream == nil)
            .help("Pull with rebase (⌥⌘X)")
            Button {
                Task { await model.git.push(root) }
            } label: {
                CountLabel(title: "Push", symbol: "arrow.up", count: status.ahead)
            }
            .disabled(isBlocked || status.branch == nil || (status.upstream != nil && status.ahead == 0))
            .help(status.upstream == nil ? "Publish the branch (⌥⌘P)" : "Push (⌥⌘P)")
            if model.git.running != nil {
                Button("Stop", systemImage: "stop.circle") { model.git.cancel() }.help("Stop git")
            }
        }
    }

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
    private var hasCount: Bool { count >= 1 }

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            if hasCount { Text(verbatim: "\(count)").monospacedDigit() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(hasCount ? "\(count)" : "")
    }
}

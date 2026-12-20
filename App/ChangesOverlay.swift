import FeatureEditor
import FeatureGit
import RunaCore
import SwiftUI

/// The changes of the open file over the editor: since the last commit, or in one commit. The editor stays below, so
/// its place and its undo are still there after *Done*.
struct ChangesOverlay: ViewModifier {
    let model: any DocumentWindow
    let appearance: EditorAppearance

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(model.history.selection != nil)
            .overlay { if let selection = model.history.selection { changes(selection) } }
            .onChange(of: model.history.selection) { old, new in
                // Keys must not reach the text below.
                if old == nil, new != nil { model.document.window?.makeFirstResponder(nil) }
            }
            .task(id: HistoryKey(document: model.document.document, change: model.gitChange)) {
                model.history.open(
                    model.document.document,
                    isInRepository: model.document.document.map { AppModel.isInRepository($0.url) } ?? false)
                await model.history.refresh(oldPath: model.oldPath)
            }
    }

    private struct HistoryKey: Equatable {
        let document: DocumentID?
        let change: RepositoryStatus?
    }

    private func changes(_ selection: HistoryModel.Selection) -> some View {
        let versions = model.history.versions
        let close = { _ = Task { await model.history.show(nil) } }
        return Group {
            switch selection {
            case .current:
                ChangesScreen(
                    title: String(localized: "Changes since the last commit"),
                    subtitle: model.document.document?.path ?? "", before: versions?.before,
                    after: model.document.text, appearance: appearance,
                    edit: { line in
                        Task {
                            await model.history.show(nil)
                            model.document.scroll(toLine: line)
                        }
                    }, close: close)
            case .commit(let commit):
                ChangesScreen(
                    title: commit.subject,
                    subtitle: [
                        commit.author, commit.date.formatted(date: .abbreviated, time: .shortened), commit.shortHash,
                    ].joined(separator: " · "), before: versions?.before, after: versions?.after ?? "",
                    appearance: appearance, close: close)
            }
        }
        .id(selection)
    }
}

extension DocumentWindow {
    /// The name in the last commit, while a rename is not committed.
    var oldPath: String? {
        gitChange?.changes.first { $0.path == document.document?.path }?.originalPath
    }

    var showsChanges: Bool {
        get { history.selection == .current }
        set { Task { await history.show(newValue ? .current : nil) } }
    }

    func showHistory() {
        inspectorTab = .history
        isInspectorPresented = true
    }
}

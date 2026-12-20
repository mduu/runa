import AppKit
import SwiftUI

/// AppKit does not tell a text view's delegate about undo and redo (seen on macOS 27.3). Without this, the document
/// would keep the text from before the undo, and save it.
@MainActor
private enum UndoReporter {
    static func report(_ notification: Notification) {
        guard let manager = notification.object as? UndoManager else { return }
        for view in [EngineTextView.current, SourceEditor.currentView] where view?.undoManager === manager {
            // The same way as for typing.
            view?.didChangeText()
        }
    }
}

extension View {
    func reportsUndo() -> some View {
        onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange)) { UndoReporter.report($0) }
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange)) {
                UndoReporter.report($0)
            }
    }
}

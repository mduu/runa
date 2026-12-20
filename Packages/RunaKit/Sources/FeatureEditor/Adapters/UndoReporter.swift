import AppKit
import SwiftUI

extension EditorLink {
    /// AppKit does not tell a text view's delegate about undo and redo (seen on macOS 27.3). Without this, the
    /// document would keep the text from before the undo, and save it.
    fileprivate func reportUndo(_ notification: Notification) {
        guard let manager = notification.object as? UndoManager else { return }
        for view in [liveView, sourceView] where view?.undoManager === manager {
            // The same way as for typing.
            view?.didChangeText()
        }
    }
}

extension View {
    func reportsUndo(to link: EditorLink) -> some View {
        onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange)) { link.reportUndo($0) }
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange)) {
                link.reportUndo($0)
            }
    }
}

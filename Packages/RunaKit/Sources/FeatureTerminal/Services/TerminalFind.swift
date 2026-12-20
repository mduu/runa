import AppKit
@preconcurrency import SwiftTerm

/// ⌘F while a terminal has the keyboard searches the terminal, not the document (as in Sylvra).
@MainActor
public enum TerminalFind {
    /// Shows the find bar of the terminal that has the focus. `false`: no terminal has it.
    public static func showIfFocused(in window: NSWindow? = NSApp.keyWindow) -> Bool {
        // Also from the field of the find bar, which lies in the terminal.
        var view = window?.firstResponder as? NSView
        while let current = view, !(current is TerminalView) { view = current.superview }
        guard let terminal = view as? TerminalView else { return false }
        let item = NSMenuItem()
        item.tag = NSTextFinder.Action.showFindInterface.rawValue
        terminal.performTextFinderAction(item)
        return true
    }
}

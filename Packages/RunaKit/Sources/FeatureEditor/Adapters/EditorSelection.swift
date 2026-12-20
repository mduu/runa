import AppKit
import RunaCore

/// A part of the open document.
public struct DocumentSelection: Equatable, Sendable {
    /// In UTF-16 units of the whole document.
    public let range: NSRange
    public let text: String

    public init(range: NSRange, text: String) {
        self.range = range
        self.text = text
    }
}

private struct ActiveEditor {
    let view: NSTextView
    let offset: Int
    /// The selection in the document.
    let range: NSRange
}

extension DocumentModel {
    /// What the user selected, or `nil` when nothing is selected.
    public func selection() -> DocumentSelection? {
        guard let editor = activeEditor, editor.range.length > 0 else { return nil }
        return part(editor.range)
    }

    /// The selection, else the section with the caret, else the whole document.
    public func selectionOrSection() -> DocumentSelection? {
        if let selection = selection() { return selection }
        let length = (text as NSString).length
        guard length > 0 else { return nil }
        guard let caret = activeEditor?.range.location else { return part(NSRange(location: 0, length: length)) }
        return part(Outline.section(at: caret, in: text))
    }

    /// Replaces a part as one undo step. Nothing happens when the document does not hold `old` there anymore.
    @discardableResult
    public func replace(_ selection: DocumentSelection, with new: String) async -> Bool {
        guard !isReadOnly, let document, part(selection.range) == selection else { return false }
        let expected = (text as NSString).replacingCharacters(in: selection.range, with: new)
        if let editor = activeEditor, selection.range.location >= editor.offset {
            let range = NSRange(location: selection.range.location - editor.offset, length: selection.range.length)
            editor.view.breakUndoCoalescing()
            editor.view.insertText(new, replacementRange: range)
            editor.view.breakUndoCoalescing()
            // The text view reports the change with the next turn of the main queue.
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        // An editor can add characters of its own. The document gets exactly the new text.
        if text != expected { edit(expected, of: document) }
        return true
    }

    /// True while the document has this text at this place.
    public func holds(_ selection: DocumentSelection) -> Bool { part(selection.range) == selection }

    private func part(_ range: NSRange) -> DocumentSelection? {
        let source = text as NSString
        guard NSMaxRange(range) <= source.length else { return nil }
        return DocumentSelection(range: range, text: source.substring(with: range))
    }

    /// The text view on screen, if it shows the text of the model. `offset`: where its text begins in the document.
    private var activeEditor: ActiveEditor? {
        let view = mode == .live ? EngineTextView.current : SourceEditor.currentView
        let offset = mode == .live ? (frontmatterBlock as NSString).length : 0
        guard let view, view.string == (text as NSString).substring(from: offset) else { return nil }
        let range = view.selectedRange()
        return ActiveEditor(
            view: view, offset: offset, range: NSRange(location: range.location + offset, length: range.length))
    }
}

extension SourceEditor {
    @MainActor static var currentView: NSTextView? {
        func find(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView, text.delegate is Coordinator { return text }
            return view.subviews.lazy.compactMap(find).first
        }
        return NSApp.windows.lazy.filter(\.isVisible).compactMap { $0.contentView.flatMap(find) }.first
    }
}

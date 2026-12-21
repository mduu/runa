import Foundation
import RunaCore

extension DocumentModel {
    public enum Banner: Equatable, Sendable {
        /// The file changed on disk while the buffer has unsaved edits.
        case changedOnDisk
        case deletedOnDisk
        case notUTF8
        /// The user took the version on disk. Their own text is still here (`keptTexts`).
        case tookTheirs
        case saveFailed(String)
    }

    /// Asks the editor to show a range.
    public struct ScrollRequest: Equatable, Sendable {
        let id = UUID()
        let range: NSRange
    }

    /// Looks for the changed lines again. Typing changes the text often, so the last call wins.
    func findChangedLines() async {
        guard let old = textBeforeClaude else {
            changedLines = []
            return
        }
        if !changedLines.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
        guard !Task.isCancelled else { return }
        let new = text
        let lines = await Task.detached { LineDiff.changedLines(from: old, to: new) }.value
        if !Task.isCancelled, new == text { changedLines = lines }
    }

    // MARK: Navigation in the document

    public func scroll(to range: NSRange) {
        scrollRequest = ScrollRequest(range: range)
        place = range.location
    }

    /// Jumps to a heading by its anchor.
    public func scroll(toAnchor anchor: String) {
        let wanted = anchor.lowercased()
        if let item = Outline.items(in: text).first(where: { $0.anchor == wanted }) { scroll(to: item.range) }
    }

    /// Jumps to a line (from 0).
    public func scroll(toLine line: Int) {
        let source = text as NSString
        var location = 0
        for _ in 0..<line where location < source.length {
            location = NSMaxRange(source.lineRange(for: NSRange(location: location, length: 0)))
        }
        guard location < source.length else { return }
        scroll(to: source.lineRange(for: NSRange(location: location, length: 0)))
    }
}

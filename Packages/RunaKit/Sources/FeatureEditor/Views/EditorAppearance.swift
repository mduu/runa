import SwiftUI

/// Text settings of the editor.
public struct EditorAppearance: Equatable, Sendable {
    public var fontSize: Double
    public var columnWidth: Double

    public init(fontSize: Double = 15, columnWidth: Double = 720) {
        self.fontSize = fontSize
        self.columnWidth = columnWidth
    }
}

/// A fenced code block on screen, for views that the app lays over it (diagrams).
public struct CodeBlock: Identifiable {
    public let id: Int
    public let language: String
    public let code: String
    /// Puts the caret into the block, so that its source shows.
    public let edit: () -> Void
}

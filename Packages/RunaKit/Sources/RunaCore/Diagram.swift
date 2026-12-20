import Foundation

/// What a diagram is drawn from.
public struct DiagramRequest: Hashable, Sendable {
    public enum Kind: String, Sendable { case mermaid }

    public let source: String
    public let kind: Kind
    public let isDark: Bool

    public init(source: String, kind: Kind = .mermaid, isDark: Bool) {
        self.source = source
        self.kind = kind
        self.isDark = isDark
    }
}

/// A drawn diagram: a PDF and its natural size in points.
public struct RenderedDiagram: Sendable {
    public let pdf: Data
    public let size: CGSize

    public init(pdf: Data, size: CGSize) {
        self.pdf = pdf
        self.size = size
    }
}

/// Draws diagrams (implemented by `FeatureDiagrams`).
public protocol DiagramRendering: Sendable {
    func render(_ request: DiagramRequest) async throws -> RenderedDiagram
}

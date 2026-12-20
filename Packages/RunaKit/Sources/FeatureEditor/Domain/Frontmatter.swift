import Foundation

/// Splits YAML frontmatter from the body. The live preview shows it as a quiet block, the buffer stays whole.
struct Frontmatter: Equatable {
    /// The block with its fences and the line break after it. Empty when there is none.
    let block: String
    let body: String

    init(_ text: String) {
        self.init(text, block: Self.block(of: text))
    }

    /// Splits at a known block.
    init(_ text: String, block: String) {
        self.block = block
        body = String(text.dropFirst(block.count))
    }

    /// The lines between the fences.
    var content: String {
        block.split(separator: "\n", omittingEmptySubsequences: false).dropFirst()
            .prefix { $0 != "---" && $0 != "..." }.joined(separator: "\n")
    }

    /// One line for the collapsed block.
    var summary: String {
        content.split(separator: "\n").first.map(String.init) ?? ""
    }

    private static func block(of text: String) -> String {
        guard text.hasPrefix("---\n") else { return "" }
        var index = text.index(text.startIndex, offsetBy: 4)
        while index < text.endIndex {
            let end = text[index...].firstIndex(of: "\n") ?? text.endIndex
            let line = text[index..<end]
            if line == "---" || line == "..." {
                return String(text[..<(end < text.endIndex ? text.index(after: end) : end)])
            }
            guard end < text.endIndex else { break }
            index = text.index(after: end)
        }
        return ""
    }
}

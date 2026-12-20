import AppKit
import DesignSystem
import MarkdownEngine

/// A tag in running text, such as `<kbd>⌘K</kbd>`. The tags hide like the stars of bold text.
struct HTMLTagExtension: MarkdownExtension {
    let tag: String

    static let all = [
        "b", "strong", "i", "em", "code", "kbd", "samp", "sub", "sup", "small", "u", "ins", "s", "del", "mark",
    ].map(HTMLTagExtension.init)

    var id: String { "html-" + tag }
    var inline: InlineSyntax? {
        InlineSyntax(open: "<\(tag)>", close: "</\(tag)>", parsesContent: !Self.code.contains(tag))
    }
    private static let code: Set<String> = ["code", "kbd", "samp"]

    func contentFont(_ font: NSFont) -> NSFont { HTMLFont.font(for: tag, from: font) }

    func contentAttributes(theme: MarkdownEditorTheme) -> [NSAttributedString.Key: Any] {
        switch tag {
        case "code", "kbd", "samp": [.backgroundColor: RunaNSColor.codeBackground]
        case "mark": [.backgroundColor: RunaNSColor.findMatch]
        case "sub": [.baselineOffset: -3]
        case "sup": [.baselineOffset: 5]
        case "u", "ins": [.underlineStyle: NSUnderlineStyle.single.rawValue]
        case "s", "del": [.strikethroughStyle: NSUnderlineStyle.single.rawValue]
        default: [:]
        }
    }

    func html(childrenHTML: String) -> String { "<\(tag)>\(childrenHTML)</\(tag)>" }
}

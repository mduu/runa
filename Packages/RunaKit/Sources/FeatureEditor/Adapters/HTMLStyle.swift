import AppKit
import DesignSystem

/// How a piece of text in an HTML block looks.
struct HTMLStyle {
    var font: NSFont
    var color = NSColor.labelColor
    var background: NSColor?
    var link: String?
    var baseline: CGFloat = 0
    var isUnderlined = false
    var isStruck = false
    var isPreformatted = false
    var alignment = NSTextAlignment.natural
    var indent: CGFloat = 0
    /// How far the mark of a list item stands before its text.
    var markerIndent: CGFloat = 0
    var cell: NSTextTableBlock?

    var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.firstLineHeadIndent = indent - markerIndent
        paragraph.headIndent = indent
        if markerIndent > 0 { paragraph.tabStops = [NSTextTab(textAlignment: .left, location: indent)] }
        paragraph.lineSpacing = 4
        if let cell { paragraph.textBlocks = [cell] }
        var result: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph, .baselineOffset: baseline,
        ]
        if let background { result[.backgroundColor] = background }
        if let link { result[.htmlLink] = link }
        if isUnderlined { result[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if isStruck { result[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return result
    }

    mutating func apply(_ tag: String, _ attributes: [String: String], isDark: Bool) {
        font = HTMLFont.font(for: tag, from: font)
        applyInline(tag, attributes, isDark: isDark)
        applyBlock(tag)
        switch (attributes["align"] ?? Self.value("text-align", in: attributes["style"]))?.lowercased() {
        case "center", "middle": alignment = .center
        case "right": alignment = .right
        case "left": alignment = .left
        default: break
        }
    }

    private mutating func applyInline(_ tag: String, _ attributes: [String: String], isDark: Bool) {
        switch tag {
        case "code", "kbd", "samp", "tt":
            background = isDark ? RunaNSColor.codeBackgroundDark : RunaNSColor.codeBackgroundLight
        case "mark": background = RunaNSColor.findMatch
        case "sub": baseline -= font.pointSize * 0.25
        case "sup": baseline += font.pointSize * 0.45
        case "u", "ins": isUnderlined = true
        case "s", "del", "strike": isStruck = true
        case "a":
            guard let target = attributes["href"], !target.isEmpty else { return }
            (link, color, isUnderlined) = (target, RunaNSColor.brandPrimary, true)
        default: break
        }
    }

    private mutating func applyBlock(_ tag: String) {
        switch tag {
        case "pre": isPreformatted = true
        case "center": alignment = .center
        case "dd": indent += 22
        case "blockquote":
            indent += 18
            color = .secondaryLabelColor
        default: break
        }
    }

    /// A property of an inline `style`.
    static func value(_ property: String, in css: String?) -> String? {
        css?.split(separator: ";").compactMap { rule -> String? in
            let parts = rule.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            return parts.count == 2 && parts[0].lowercased() == property ? parts[1] : nil
        }.first
    }
}

/// Fonts for HTML tags, in blocks and in running text.
enum HTMLFont {
    static func font(for tag: String, from font: NSFont) -> NSFont {
        switch tag {
        case "b", "strong", "summary", "th", "dt", "h4", "h5", "h6": bold(font)
        case "h1": bold(scaled(font, by: 1.75))
        case "h2": bold(scaled(font, by: 1.45))
        case "h3": bold(scaled(font, by: 1.2))
        case "i", "em", "var", "address": italic(font)
        case "code", "kbd", "samp", "tt", "pre": code(font)
        case "sub", "sup": scaled(font, by: 0.75)
        case "small": scaled(font, by: 0.85)
        default: font
        }
    }

    static func bold(_ font: NSFont) -> NSFont { adding(.bold, to: font) }
    static func italic(_ font: NSFont) -> NSFont { adding(.italic, to: font) }
    static func scaled(_ font: NSFont, by factor: CGFloat) -> NSFont {
        NSFont(descriptor: font.fontDescriptor, size: font.pointSize * factor) ?? font
    }
    static func code(_ font: NSFont) -> NSFont {
        .monospacedSystemFont(ofSize: font.pointSize * 0.9, weight: .regular)
    }

    private static func adding(_ trait: NSFontDescriptor.SymbolicTraits, to font: NSFont) -> NSFont {
        let traits = font.fontDescriptor.symbolicTraits.union(trait)
        return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: font.pointSize) ?? font
    }
}

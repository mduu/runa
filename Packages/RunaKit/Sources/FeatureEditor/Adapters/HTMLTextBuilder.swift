import AppKit
import RunaCore

/// Turns HTML into text with attributes.
@MainActor
struct HTMLTextBuilder {
    let document: DocumentID
    let width: CGFloat
    let font: NSFont
    let isDark: Bool
    var files: [URL: Date?] = [:]
    var result = NSMutableAttributedString()
    /// Blank space is due before the next text, with the look of the place where it stands.
    var space: HTMLStyle?

    init(document: DocumentID, width: CGFloat, font: NSFont, isDark: Bool) {
        (self.document, self.width, self.font, self.isDark) = (document, width, font, isDark)
    }

    mutating func text(of nodes: [HTMLNode]) -> NSAttributedString {
        result = NSMutableAttributedString()
        add(nodes, HTMLStyle(font: font))
        // The last block ends its line, but the picture needs no empty line there. A table cell keeps its end.
        if result.string.hasSuffix("\n"), !isInTable(at: result.length - 1) {
            result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1))
        }
        return result
    }

    private func isInTable(at index: Int) -> Bool {
        let paragraph = result.attribute(.paragraphStyle, at: index, effectiveRange: nil) as? NSParagraphStyle
        return paragraph?.textBlocks.isEmpty == false
    }

    mutating func add(_ nodes: [HTMLNode], _ style: HTMLStyle) {
        for node in nodes {
            switch node {
            case .text(let text): add(text, style)
            case .element(let name, let attributes, let children): add(name, attributes, children, style)
            }
        }
    }

    private mutating func add(_ text: String, _ style: HTMLStyle) {
        if style.isPreformatted {
            result.append(NSAttributedString(string: text, attributes: style.attributes))
            return
        }
        for (index, word) in text.split(omittingEmptySubsequences: false, whereSeparator: Self.isSpace).enumerated() {
            if index > 0, space == nil { space = style }
            guard !word.isEmpty else { continue }
            addSpace()
            result.append(NSAttributedString(string: String(word), attributes: style.attributes))
        }
    }

    /// Not the hard space.
    private static func isSpace(_ character: Character) -> Bool {
        character == " " || character == "\t" || character.isNewline
    }

    var isAtLineStart: Bool { result.length == 0 || result.string.hasSuffix("\n") }

    mutating func addSpace() {
        if let space, !isAtLineStart { result.append(NSAttributedString(string: " ", attributes: space.attributes)) }
        space = nil
    }

    mutating func endLine(_ style: HTMLStyle, always: Bool = false) {
        space = nil
        if always || !isAtLineStart {
            result.append(NSAttributedString(string: "\n", attributes: style.attributes))
        }
    }

    private mutating func add(
        _ name: String, _ attributes: [String: String], _ children: [HTMLNode], _ outer: HTMLStyle
    ) {
        var style = outer
        switch name {
        case "br": endLine(style, always: true)
        case "hr":
            endLine(style)
            addAttachment(LineCell(width: width), style)
            endLine(style)
        case "img": addImage(attributes, style)
        case "picture": addPicture(children, style)
        case "source": break
        case "table": addTable(children, style)
        default:
            style.apply(name, attributes, isDark: isDark)
            guard HTMLFragment.blocks.contains(name) else { return add(children, style) }
            addBlock(name, attributes, children, style)
        }
    }

    private mutating func addBlock(
        _ name: String, _ attributes: [String: String], _ children: [HTMLNode], _ outer: HTMLStyle
    ) {
        var style = outer
        endLine(style)
        let start = result.length
        switch name {
        case "ul", "ol":
            style.indent += 22
            var number = Int(attributes["start"] ?? "") ?? 1
            for case .element("li", _, let item) in children {
                var marker = style
                marker.markerIndent = 18
                result.append(
                    NSAttributedString(string: name == "ol" ? "\(number).\t" : "•\t", attributes: marker.attributes))
                add(item, style)
                endLine(style)
                number += 1
            }
        case "summary":
            result.append(NSAttributedString(string: "▾ ", attributes: style.attributes))
            add(children, style)
        default: add(children, style)
        }
        endLine(style)
        let spacing: CGFloat =
            ["p", "h1", "h2", "h3", "h4", "h5", "h6", "pre"].contains(name) ? font.pointSize * 0.6 : 0
        // Space goes between two blocks only.
        if spacing > 0, start > 0, result.length > start { addSpacing(spacing, at: start) }
    }

    private mutating func addSpacing(_ spacing: CGFloat, at index: Int) {
        let range = (result.string as NSString).paragraphRange(for: NSRange(location: index, length: 0))
        guard let old = result.attribute(.paragraphStyle, at: index, effectiveRange: nil) as? NSParagraphStyle,
            let paragraph = old.mutableCopy() as? NSMutableParagraphStyle
        else { return }
        paragraph.paragraphSpacingBefore = spacing
        result.addAttribute(.paragraphStyle, value: paragraph, range: range)
    }
}

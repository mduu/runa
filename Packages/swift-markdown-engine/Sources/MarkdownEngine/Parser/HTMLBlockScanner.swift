//
//  HTMLBlockScanner.swift
//  MarkdownEngine
//
//  RUNA: not in the original engine. Finds blocks of raw HTML. They run through
//  the engine as `.table` blocks: opaque, drawn as one image by
//  `MarkdownEditorServices.html`, with the source visible around the caret.
//  Inline tags come from `InlineParser`.
//

import Foundation

enum HTMLBlockScanner {

    /// Tags that start a block also without other content on the line (CommonMark, HTML block type 6).
    private static let blockTags: Set<String> = [
        "address", "article", "aside", "blockquote", "center", "dd", "details", "div", "dl", "dt", "figcaption",
        "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "header", "hr", "iframe", "li", "main", "nav",
        "ol", "p", "picture", "pre", "script", "section", "source", "style", "summary", "table", "tbody", "td", "tfoot",
        "th", "thead", "tr", "ul", "video",
    ]
    /// Tags that start a block only if the block has no text of its own, for example a row of badges.
    private static let imageTags: Set<String> = ["a", "img", "br"]

    private static let tag = try! NSRegularExpression(
        pattern: #"</?[A-Za-z][A-Za-z0-9-]*(?:\s(?:[^"'>]|"[^"]*"|'[^']*')*)?/?>"#)

    /// Whether the source of a `.table` block is HTML. A GFM table starts with a pipe.
    static func isHTML(_ source: String) -> Bool {
        source.utf16.first { $0 != 0x20 && $0 != 0x09 } == 0x3C
    }

    static func isComment(_ source: String) -> Bool {
        source.drop { $0 == " " || $0 == "\t" }.hasPrefix("<!--")
    }

    /// The last line of the block that starts at `start`, or nil if none starts there.
    static func end(from start: Int, count: Int, interruptsParagraph: Bool = false, line: (Int) -> String) -> Int? {
        let first = line(start)
        let content = first.drop { $0 == " " }
        guard content.first == "<", first.count - content.count < 4 else { return nil }

        if content.hasPrefix("<!--") {
            var i = start
            while i < count {
                let text = line(i)
                if let close = text.range(of: "-->") {
                    // Text after the comment belongs to a paragraph.
                    return text[close.upperBound...].allSatisfy(\.isWhitespace) ? i : nil
                }
                i += 1
            }
            return nil
        }

        let name = content.dropFirst().drop { $0 == "/" }.prefix { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let after = content.dropFirst().drop { $0 == "/" }.dropFirst(name.count).first
        guard !name.isEmpty, after == nil || after == ">" || after == "/" || after?.isWhitespace == true else { return nil }
        let isBlockTag = blockTags.contains(name.lowercased())
        guard isBlockTag || (!interruptsParagraph && imageTags.contains(name.lowercased())) else { return nil }

        var last = start
        while last + 1 < count, !line(last + 1).allSatisfy(\.isWhitespace) { last += 1 }
        guard !isBlockTag else { return last }
        let source = (start...last).map(line).joined()
        let text = tag.stringByReplacingMatches(
            in: source, range: NSRange(location: 0, length: (source as NSString).length), withTemplate: "")
        return text.allSatisfy(\.isWhitespace) && source.range(of: "<img", options: .caseInsensitive) != nil ? last : nil
    }

    /// The ranges of the tags, to mute them while the source shows.
    static func tags(in source: String) -> [NSRange] {
        tag.matches(in: source, range: NSRange(location: 0, length: (source as NSString).length)).map(\.range)
    }
}

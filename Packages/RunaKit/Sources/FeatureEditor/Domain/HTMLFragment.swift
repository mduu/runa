import Foundation

/// A part of a raw HTML block in Markdown.
indirect enum HTMLNode: Equatable, Sendable {
    case text(String)
    case element(String, attributes: [String: String], children: [HTMLNode])
}

/// Reads the HTML that READMEs use. It builds a tree and runs nothing.
enum HTMLFragment {
    /// Runa shows a block with any other tag as its source, so that nothing is hidden.
    static let supported: Set<String> = blocks.union(inlines).union(voids).union(["picture"])
    static let blocks: Set<String> = [
        "address", "article", "aside", "blockquote", "center", "dd", "details", "div", "dl", "dt", "figcaption",
        "figure", "footer", "h1", "h2", "h3", "h4", "h5", "h6", "header", "li", "main", "nav", "ol", "p", "pre",
        "section", "summary", "table", "tbody", "td", "tfoot", "th", "thead", "tr", "ul",
    ]
    private static let inlines: Set<String> = [
        "a", "b", "code", "del", "em", "font", "i", "ins", "kbd", "mark", "s", "samp", "small", "span", "strike",
        "strong", "sub", "sup", "tt", "u", "var",
    ]
    private static let voids: Set<String> = ["br", "hr", "img", "source"]

    /// `nil` if the source has a tag that Runa does not draw.
    static func parse(_ source: String) -> [HTMLNode]? {
        var builder = TreeBuilder()
        var rest = Substring(source)
        while !rest.isEmpty {
            guard let start = rest.firstIndex(of: "<") else {
                builder.add(.text(decode(rest)))
                break
            }
            if start > rest.startIndex { builder.add(.text(decode(rest[..<start]))) }
            rest = rest[start...]
            if rest.hasPrefix("<!--") {
                guard let end = rest.range(of: "-->") else { return nil }
                rest = rest[end.upperBound...]
            } else if let match = rest.prefixMatch(of: tag) {
                rest = rest[match.range.upperBound...]
                let name = match.2.lowercased()
                guard supported.contains(name) else { return nil }
                if match.1 != nil { builder.close(name) } else { builder.open(name, attributes(match.3)) }
            } else {
                builder.add(.text("<"))
                rest = rest.dropFirst()
            }
        }
        return builder.finish()
    }

    private struct TreeBuilder {
        private struct Open {
            let name: String
            var attributes: [String: String] = [:]
            var children: [HTMLNode] = []
        }

        private var stack = [Open(name: "")]
        /// `<li>`, `<td>` and their relatives do not need a closing tag.
        private static let impliedEnd: [String: Set<String>] = [
            "li": ["li"], "td": ["td", "th"], "th": ["td", "th"], "tr": ["tr"], "dt": ["dt", "dd"], "dd": ["dt", "dd"],
        ]

        mutating func add(_ node: HTMLNode) { stack[stack.count - 1].children.append(node) }

        mutating func open(_ name: String, _ attributes: [String: String]) {
            guard !voids.contains(name) else { return add(.element(name, attributes: attributes, children: [])) }
            if let last = stack.last?.name, HTMLFragment.TreeBuilder.impliedEnd[name]?.contains(last) == true {
                unwind(to: stack.count - 1)
            }
            stack.append(Open(name: name, attributes: attributes))
        }

        /// A closing tag without its opener belongs to a block before.
        mutating func close(_ name: String) {
            if let depth = stack.lastIndex(where: { $0.name == name }), depth > 0 { unwind(to: depth) }
        }

        mutating func finish() -> [HTMLNode] {
            unwind(to: 1)
            return stack[0].children
        }

        private mutating func unwind(to depth: Int) {
            while stack.count > depth {
                let last = stack.removeLast()
                add(.element(last.name, attributes: last.attributes, children: last.children))
            }
        }
    }

    private static func attributes(_ source: Substring) -> [String: String] {
        var result: [String: String] = [:]
        for match in source.matches(of: attribute) {
            let value = match.2 ?? match.3 ?? match.4 ?? ""
            let name = match.1.lowercased()
            if result[name] == nil { result[name] = decode(value) }
        }
        return result
    }

    static func decode(_ text: Substring) -> String {
        guard text.contains("&") else { return String(text) }
        return String(text).replacing(entity) { match in
            let name = match.1
            if name.hasPrefix("#") {
                let digits = name.dropFirst()
                let code = digits.lowercased().hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
                return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(match.0)
            }
            return entities[String(name)] ?? String(match.0)
        }
    }

    private static let entities = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{A0}", "middot": "·", "bull": "•",
        "copy": "©", "reg": "®", "trade": "™", "mdash": "—", "ndash": "–", "hellip": "…", "rarr": "→", "larr": "←",
        "laquo": "«", "raquo": "»", "check": "✓", "star": "☆", "starf": "★", "ensp": "\u{2002}", "emsp": "\u{2003}",
    ]

    private nonisolated(unsafe) static let tag =
        /<(\/)?([A-Za-z][A-Za-z0-9-]*)((?:[\s\/](?:[^"'>]|"[^"]*"|'[^']*')*)?)>/
    private nonisolated(unsafe) static let attribute =
        /([A-Za-z_:][A-Za-z0-9_:.-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/
    private nonisolated(unsafe) static let entity = /&(#?[A-Za-z0-9]+);/
}

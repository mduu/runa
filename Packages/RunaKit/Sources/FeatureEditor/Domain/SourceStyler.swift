import Foundation

/// Where the source mode colours a text (adapted from Mina): pure and line based.
enum SourceStyler {
    enum Style: Equatable { case heading, marker, code, link }

    struct Span: Equatable {
        let range: NSRange
        let style: Style
    }

    private struct Rule {
        let expression: NSRegularExpression
        let group: Int
        let style: Style

        init?(_ pattern: String, group: Int = 0, _ style: Style) {
            guard let expression = try? NSRegularExpression(pattern: pattern, options: .anchorsMatchLines) else {
                return nil
            }
            self.expression = expression
            self.group = group
            self.style = style
        }
    }

    private static let rules = [
        Rule(#"^#{1,6}\s.*$"#, .heading),
        Rule(#"^\s*([-*+]|\d+[.)])\s"#, group: 1, .marker),
        Rule(#"^\s*(>+)"#, group: 1, .marker),
        Rule(#"`[^`\n]+`"#, .code),
        Rule(#"\[[^\]\n]+\]\([^)\n]+\)"#, .link),
    ].compactMap(\.self)

    static func spans(in text: String) -> [Span] {
        let source = text as NSString
        let whole = NSRange(location: 0, length: source.length)
        var fences: [NSRange] = []
        var open: Int?
        source.enumerateSubstrings(in: whole, options: [.byLines, .substringNotRequired]) { _, line, _, _ in
            let start = source.substring(with: NSRange(location: line.location, length: min(line.length, 12)))
                .trimmingCharacters(in: .whitespaces)
            guard start.hasPrefix("```") || start.hasPrefix("~~~") else { return }
            if let begin = open {
                fences.append(NSRange(location: begin, length: NSMaxRange(line) - begin))
                open = nil
            } else {
                open = line.location
            }
        }
        if let open { fences.append(NSRange(location: open, length: source.length - open)) }
        var spans: [Span] = []
        for rule in rules {
            for match in rule.expression.matches(in: text, range: whole) {
                spans.append(Span(range: match.range(at: rule.group), style: rule.style))
            }
        }
        // Code blocks come last and win over the rest.
        return spans + fences.map { Span(range: $0, style: .code) }
    }
}

import Foundation

/// A short, readable branch name from the user's words. No model call is necessary.
public enum BranchSlug {
    static let maxLength = 40

    public static func make(_ text: String) -> String {
        // ä → a, é → e. Everything that is not a letter or digit becomes a dash.
        let plain = text.applyingTransform(.toLatin, reverse: false) ?? text
        let folded = plain.folding(
            options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")
        )
        .lowercased()
        let words = folded.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        var slug = ""
        for word in words {
            let next = slug.isEmpty ? String(word) : slug + "-" + word
            if next.count > maxLength { break }
            slug = next
        }
        if slug.isEmpty { slug = String(words.first?.prefix(maxLength) ?? "change") }
        return slug
    }

    public static func branch(for text: String) -> String { "runa/" + make(text) }
}

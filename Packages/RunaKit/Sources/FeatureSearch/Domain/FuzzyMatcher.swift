import Foundation

/// Scores how well a query fits a name and a path. Higher is better, `nil` is no match.
public enum FuzzyMatcher {
    public static func score(_ query: String, name: String, path: String) -> Int? {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return 0 }
        let (name, path) = (Array(name.lowercased().utf8), Array(path.lowercased().utf8))
        var total = 0
        for word in words {
            let word = Array(word.utf8)
            // A match in the name counts more than one in the path.
            if let score = score(word, in: name) {
                total += score + 60
            } else if let score = score(word, in: path) {
                total += score
            } else {
                return nil
            }
        }
        return total - min(path.count, 40) / 4
    }

    private static func score(_ query: [UInt8], in text: [UInt8]) -> Int? {
        var (score, position, previous) = (0, 0, -2)
        for letter in query {
            guard let found = text[position...].firstIndex(of: letter) else { return nil }
            score += 1
            if found == previous + 1 { score += 8 }
            if found == 0 || isSeparator(text[found - 1]) { score += 10 }
            previous = found
            position = found + 1
        }
        return score
    }

    private static func isSeparator(_ byte: UInt8) -> Bool {
        "/-_. ".utf8.contains(byte)
    }
}

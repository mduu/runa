import Foundation

/// Which lines are different, for the marks beside the text.
enum LineDiff {
    /// The new or changed lines of `new`, each with its line break, in UTF-16 units. Neighbours are one range.
    static func changedLines(from old: String, to new: String) -> [NSRange] {
        let before = old.split(separator: "\n", omittingEmptySubsequences: false)
        let after = new.split(separator: "\n", omittingEmptySubsequences: false)
        let inserted = Set(after.difference(from: before).insertions.map(offset))
        var ranges: [NSRange] = []
        var location = 0
        for (index, line) in after.enumerated() {
            let length = line.utf16.count + 1
            if inserted.contains(index) {
                if let last = ranges.last, NSMaxRange(last) == location {
                    ranges[ranges.count - 1].length += length
                } else {
                    ranges.append(NSRange(location: location, length: length))
                }
            }
            location += length
        }
        return ranges
    }

    private static func offset(_ change: CollectionDifference<Substring>.Change) -> Int {
        switch change {
        case .insert(let offset, _, _), .remove(let offset, _, _): offset
        }
    }
}

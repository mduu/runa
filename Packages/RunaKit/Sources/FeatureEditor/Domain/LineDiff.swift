import Foundation

/// A simple line diff for *Show Changes* (context, `-` and `+` lines).
enum LineDiff {
    static func text(from old: String, to new: String, context: Int = 3) -> String {
        let before = old.split(separator: "\n", omittingEmptySubsequences: false)
        let after = new.split(separator: "\n", omittingEmptySubsequences: false)
        let changes = after.difference(from: before)
        let removed = Set(changes.removals.map(offset))
        let inserted = Set(changes.insertions.map(offset))
        var lines: [(text: String, isChange: Bool)] = []
        var (left, right) = (0, 0)
        while left < before.count || right < after.count {
            if removed.contains(left) {
                lines.append(("-" + before[left], true))
                left += 1
            } else if inserted.contains(right) {
                lines.append(("+" + after[right], true))
                right += 1
            } else {
                lines.append((" " + before[left], false))
                left += 1
                right += 1
            }
        }
        var result: [String] = []
        var skipped = false
        for index in lines.indices {
            let near = lines[max(0, index - context)...min(lines.count - 1, index + context)]
            if near.contains(where: \.isChange) {
                if skipped { result.append("@@") }
                skipped = false
                result.append(lines[index].text)
            } else {
                skipped = true
            }
        }
        return result.joined(separator: "\n")
    }

    private static func offset(_ change: CollectionDifference<Substring>.Change) -> Int {
        switch change {
        case .insert(let offset, _, _), .remove(let offset, _, _): offset
        }
    }
}

import Foundation

/// Lines up two lists: equal elements, then similar ones between them.
enum SequencePairing {
    struct Pair<Element> {
        var old: Element?
        var new: Element?
        /// Equal, but shown as removed and added, because both sides of it changed.
        var isSplit = false
        var isChange: Bool { old == nil || new == nil || isSplit }
    }

    /// - Parameter similarity: 0…1. Elements below `threshold` are not a pair.
    static func pairs<Element, Key: Hashable>(
        _ old: [Element], _ new: [Element], key: (Element) -> Key, threshold: Double = 0.4,
        similarity: (Element, Element) -> Double
    ) -> [Pair<Element>] {
        let changes = new.map(key).difference(from: old.map(key))
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in changes {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var result: [Pair<Element>] = []
        var (left, right) = (0, 0)
        while left < old.count || right < new.count {
            let (firstOld, firstNew) = (left, right)
            while left < old.count, removed.contains(left) { left += 1 }
            while right < new.count, inserted.contains(right) { right += 1 }
            if left > firstOld || right > firstNew {
                result += similarPairs(
                    Array(old[firstOld..<left]), Array(new[firstNew..<right]), threshold, similarity)
            }
            guard left < old.count, right < new.count else { continue }
            result.append(Pair(old: old[left], new: new[right]))
            left += 1
            right += 1
        }
        return result
    }

    /// The best pairs that keep the order in both lists.
    private static func similarPairs<Element>(
        _ old: [Element], _ new: [Element], _ threshold: Double, _ similarity: (Element, Element) -> Double
    ) -> [Pair<Element>] {
        // Two lists this long are a new text, and the comparison of all with all takes too long.
        guard !old.isEmpty, !new.isEmpty, old.count * new.count <= 10_000 else {
            return old.map { Pair(old: $0) } + new.map { Pair(new: $0) }
        }
        let scores = old.map { left in
            new.map { right in
                let score = similarity(left, right)
                return score >= threshold ? score : 0
            }
        }
        var best = Array(repeating: Array(repeating: 0.0, count: new.count + 1), count: old.count + 1)
        for i in old.indices.reversed() {
            for j in new.indices.reversed() {
                best[i][j] = max(best[i + 1][j], best[i][j + 1])
                if scores[i][j] > 0 { best[i][j] = max(best[i][j], scores[i][j] + best[i + 1][j + 1]) }
            }
        }
        var result: [Pair<Element>] = []
        var (i, j) = (0, 0)
        while i < old.count || j < new.count {
            if i < old.count, j < new.count, scores[i][j] > 0, best[i][j] == scores[i][j] + best[i + 1][j + 1] {
                result.append(Pair(old: old[i], new: new[j]))
                (i, j) = (i + 1, j + 1)
            } else if i < old.count, j >= new.count || best[i + 1][j] >= best[i][j + 1] {
                result.append(Pair(old: old[i]))
                i += 1
            } else {
                result.append(Pair(new: new[j]))
                j += 1
            }
        }
        return result
    }
}

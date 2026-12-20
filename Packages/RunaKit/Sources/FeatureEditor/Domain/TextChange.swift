import Foundation

/// How much of a text an edit touched.
enum TextChange {
    /// The length of the part between the common start and the common end, the longer of both texts (UTF-8).
    static func size(from old: String, to new: String) -> Int {
        let (old, new) = (Array(old.utf8), Array(new.utf8))
        let shorter = min(old.count, new.count)
        var start = 0
        while start < shorter, old[start] == new[start] { start += 1 }
        var end = 0
        while end < shorter - start, old[old.count - 1 - end] == new[new.count - 1 - end] { end += 1 }
        return max(old.count, new.count) - start - end
    }
}

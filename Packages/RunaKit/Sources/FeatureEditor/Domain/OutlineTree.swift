import Foundation

/// The outline as the inspector shows it: the title, the rows that are not in a collapsed section, and the place of
/// the user. Pure.
public struct OutlineTree: Equatable, Sendable {
    public struct Row: Identifiable, Equatable, Sendable {
        public let item: OutlineItem
        /// 0 for the top level of the list.
        public let depth: Int
        /// Headings below it, down to the next heading of the same or a higher level.
        public let descendants: Int
        public let isCollapsed: Bool
        /// The heading of the user's place, or the visible heading that holds it.
        public let isCurrent: Bool
        /// A heading above the current one.
        public let isOnPath: Bool

        public var id: String { item.anchor }
    }

    /// The one `#` heading at the top, shown as the title and not as a row.
    public let title: OutlineItem?
    public let rows: [Row]
    /// From the top level to the current heading.
    public let path: [OutlineItem]

    /// - Parameters:
    ///   - place: where the user is in the document, in UTF-16 units. `nil`: nowhere yet.
    ///   - collapsed: the anchors of the collapsed headings.
    public init(items: [OutlineItem], place: Int?, collapsed: Set<String>) {
        let isTitle = items.first?.level == 1 && items.dropFirst().allSatisfy { $0.level > 1 }
        title = isTitle ? items.first : nil
        let listed = isTitle ? Array(items.dropFirst()) : items
        let current = place.flatMap { place in listed.lastIndex { $0.range.location <= place } }
        var path: [Int] = []
        if let current {
            var level = listed[current].level + 1
            for index in stride(from: current, through: 0, by: -1) where listed[index].level < level {
                path.insert(index, at: 0)
                level = listed[index].level
            }
        }
        self.path = path.map { listed[$0] }
        let top = listed.map(\.level).min() ?? 1
        var rows: [Row] = []
        var hiddenBelow: Int?
        var shownOnPath: Int?
        for (index, item) in listed.enumerated() {
            if let level = hiddenBelow, item.level > level { continue }
            hiddenBelow = nil
            let descendants = listed[(index + 1)...].prefix { $0.level > item.level }.count
            let isCollapsed = descendants > 0 && collapsed.contains(item.anchor)
            if isCollapsed { hiddenBelow = item.level }
            if path.contains(index) { shownOnPath = rows.count }
            rows.append(
                Row(
                    item: item, depth: item.level - top, descendants: descendants, isCollapsed: isCollapsed,
                    isCurrent: false, isOnPath: path.contains(index)))
        }
        // The deepest visible heading of the path stands for the place, also when its section is collapsed.
        if let shown = shownOnPath {
            let row = rows[shown]
            rows[shown] = Row(
                item: row.item, depth: row.depth, descendants: row.descendants, isCollapsed: row.isCollapsed,
                isCurrent: true, isOnPath: false)
        }
        self.rows = rows
    }
}

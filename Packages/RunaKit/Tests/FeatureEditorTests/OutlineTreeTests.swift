import Foundation
import Testing

@testable import FeatureEditor

struct OutlineTreeTests {
    private let text = """
        # Runbook
        ## Part 1
        ### Diagram
        ```mermaid
        graph TD; A-->B
        ```
        ### Phases
        | Phase | Goal |
        | :--- | ---: |
        ### Gates
        - [x] One
        * [ ] Two
        1. [X] Three
        - [ ]not a box
        ```
        - [ ] in code
        ```
        ---
        ## Part 2
        ### Step
        #### Checks
        #### Way back
        """

    private func place(of title: String) -> Int { (text as NSString).range(of: title).location }

    @Test func knowsWhatASectionHolds() {
        let items = Outline.items(in: text)
        let content = Dictionary(uniqueKeysWithValues: items.map { ($0.title, $0.content) })
        #expect(content["Diagram"] == OutlineContent(hasDiagram: true))
        #expect(content["Phases"] == OutlineContent(hasTable: true))
        #expect(content["Gates"] == OutlineContent(tasksDone: 2, tasks: 3))
        // A rule of dashes is no table, and the sub-headings keep their own content.
        #expect(content["Part 1"] == OutlineContent() && content["Part 2"] == OutlineContent())
    }

    @Test func showsTheTitleThePlaceAndThePath() {
        let tree = OutlineTree(items: Outline.items(in: text), place: place(of: "Way back") + 3, collapsed: [])
        #expect(tree.title?.title == "Runbook")
        #expect(tree.rows.map(\.depth) == [0, 1, 1, 1, 0, 1, 2, 2])
        #expect(tree.rows.filter(\.isCurrent).map(\.item.title) == ["Way back"])
        #expect(tree.rows.filter(\.isOnPath).map(\.item.title) == ["Part 2", "Step"])
        #expect(tree.path.map(\.title) == ["Part 2", "Step", "Way back"])
        // Before the first heading of the list: no place yet.
        #expect(OutlineTree(items: Outline.items(in: text), place: 0, collapsed: []).path.isEmpty)
    }

    @Test func aCollapsedSectionHidesItsHeadingsAndStandsForThePlace() {
        let items = Outline.items(in: text)
        let tree = OutlineTree(items: items, place: place(of: "Checks"), collapsed: ["part-2"])
        #expect(tree.rows.map(\.item.title) == ["Part 1", "Diagram", "Phases", "Gates", "Part 2"])
        let part = tree.rows[4]
        #expect(part.isCollapsed && part.descendants == 3 && part.isCurrent && !part.isOnPath)
        // A heading without sub-headings does not collapse.
        let leaf = OutlineTree(items: items, place: nil, collapsed: ["gates"])
        #expect(leaf.rows.first { $0.item.title == "Gates" }?.isCollapsed == false)
    }

    @Test func listsEveryLevelWithoutOneTitle() {
        let tree = OutlineTree(items: Outline.items(in: "# One\n## A\n# Two\n"), place: nil, collapsed: [])
        #expect(tree.title == nil && tree.rows.map(\.depth) == [0, 1, 0])
    }
}

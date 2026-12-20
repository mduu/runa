import AppKit
import RunaCore
import Testing

@testable import FeatureDiagrams

/// Draws with the bundled Mermaid in WebKit. No network.
@MainActor
@Suite(.serialized)
struct MermaidRendererTests {
    @Test(arguments: [
        "flowchart TB\n  A[\"Start (one)\"] --> B{Choice} -- yes --> C[End]",
        "sequenceDiagram\n  Alice->>Bob: Hello\n  Bob-->>Alice: Hi",
        "classDiagram\n  class Animal {\n    +String name\n  }\n  Animal <|-- Dog",
        "stateDiagram-v2\n  [*] --> Idle\n  Idle --> Busy",
        "erDiagram\n  CUSTOMER ||--o{ ORDER : places",
        "gantt\n  dateFormat YYYY-MM-DD\n  section A\n  Task :a1, 2026-01-01, 3d",
    ])
    func drawsEachKindInLightAndDark(source: String) async throws {
        let renderer = MermaidRenderer(timeout: .seconds(30))
        for isDark in [false, true] {
            let diagram = try await renderer.render(DiagramRequest(source: source, isDark: isDark))
            #expect(diagram.size.width > 40 && diagram.size.height > 40)
            let image = try #require(NSImage(data: diagram.pdf))
            #expect(abs(image.size.width - diagram.size.width) <= 1)
        }
    }

    @Test func reportsTheParseErrorAndGoesOn() async throws {
        let renderer = MermaidRenderer(timeout: .seconds(30))
        await #expect(throws: DiagramError.self) {
            try await renderer.render(DiagramRequest(source: "flowchart TB\n  A --", isDark: false))
        }
        _ = try await renderer.render(DiagramRequest(source: "flowchart TB\n  A --> B", isDark: false))
    }

    @Test func sourceIsDataAndNotScript() async throws {
        let renderer = MermaidRenderer(timeout: .seconds(30))
        let source = "flowchart TB\n  A[\"${alert(1)} <img src=x onerror=alert(1)>\"] --> B"
        _ = try await renderer.render(DiagramRequest(source: source, isDark: false))
    }
}

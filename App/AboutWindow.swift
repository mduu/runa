import AppKit
import FeatureUpdates
import SwiftUI

/// *About Runa*: a fixed size, no title bar, the canvas up to the edges.
struct AboutWindow: Scene {
    static let id = "about"
    private static let project = "https://github.com/mduu/runa"

    let checkForUpdates: () -> Void

    var body: some Scene {
        Window("About Runa", id: Self.id) {
            AboutView(
                icon: Image(nsImage: NSApplication.shared.applicationIconImage),
                version: Self.info("CFBundleShortVersionString") ?? "", build: Self.info("CFBundleVersion"),
                copyright: Self.info("NSHumanReadableCopyright") ?? "", author: "Marc Dürst",
                authorURL: URL(string: "https://marcduerst.com"), projectURL: URL(string: Self.project),
                licenseURL: URL(string: Self.project + "/blob/main/LICENSE"), acknowledgements: Self.software,
                checkForUpdates: checkForUpdates
            )
            .fixedSize()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .windowBackgroundDragBehavior(.enabled)
        .defaultPosition(.center)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: [])
        .commandsRemoved()
    }

    private static func info(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }

    /// A new dependency needs an entry here, and its licence in `App/Licenses`.
    private static let software = [
        software(
            "swift-markdown-engine", String(localized: "The live preview (a changed copy)"), "Apache 2.0",
            "werk-42/swift-markdown-engine"),
        software(
            "highlight.js", String(localized: "Colours in code blocks"), "BSD 3-Clause", "highlightjs/highlight.js"),
        software("Mermaid", String(localized: "Diagrams"), "MIT", "mermaid-js/mermaid"),
        software("SwiftTerm", String(localized: "The terminal"), "MIT", "migueldeicaza/SwiftTerm"),
    ]

    private static func software(
        _ name: String, _ purpose: String, _ license: String, _ repository: String
    ) -> Acknowledgement {
        let file = Bundle.main.url(forResource: name, withExtension: "txt")
        return Acknowledgement(
            name: name, purpose: purpose, url: URL(string: "https://github.com/" + repository), license: license,
            notice: file.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
    }
}

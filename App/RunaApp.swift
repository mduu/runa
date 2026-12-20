import FeatureDiagrams
import SwiftUI

/// The `App` target composes the feature slices.
@main
struct RunaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    static let diagramWindow = "diagram"
    static let aboutWindow = "about"

    var body: some Scene {
        Window("Runa", id: "main") {
            RootScreen(model: delegate.model)
        }
        .defaultSize(width: 1280, height: 820)
        .commands { RunaCommands(model: delegate.model) }

        WindowGroup("Diagram", id: Self.diagramWindow, for: String.self) { $source in
            if let source { DiagramZoomView(source: source, renderer: delegate.model.diagrams) }
        }
        .defaultSize(width: 1000, height: 720)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Window("About Runa", id: Self.aboutWindow) { AboutView() }
            .windowResizability(.contentSize)
            .restorationBehavior(.disabled)
            .commandsRemoved()

        Settings { SettingsView(worktrees: delegate.model.worktrees) }
    }
}

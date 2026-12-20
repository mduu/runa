import FeatureDiagrams
import SwiftUI

/// The `App` target composes the feature slices.
@main
struct RunaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    static let mainWindow = "main"
    static let fileWindow = "file"
    static let diagramWindow = "diagram"
    static let aboutWindow = "about"

    var body: some Scene {
        delegate.model.windows = AppModel.Windows(
            main: { [openWindow] in openWindow(id: Self.mainWindow) },
            file: { [openWindow] in openWindow(id: Self.fileWindow, value: $0) },
            settings: { [openSettings] in openSettings() })
        return scenes
    }

    @SceneBuilder private var scenes: some Scene {
        // The app opens its windows itself, also for files from Finder: a single file needs no main window.
        Window("Runa", id: Self.mainWindow) {
            RootScreen(model: delegate.model)
        }
        .defaultSize(width: 1280, height: 820)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: [])
        .commands { RunaCommands(model: delegate.model) }

        WindowGroup("File", id: Self.fileWindow, for: URL.self) { $url in
            if let url { FileScreen(model: delegate.model.file(url), app: delegate.model) }
        }
        .defaultSize(width: 860, height: 900)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: [])
        .commandsRemoved()

        WindowGroup("Diagram", id: Self.diagramWindow, for: String.self) { $source in
            if let source { DiagramZoomView(source: source, renderer: delegate.model.diagrams) }
        }
        .defaultSize(width: 1000, height: 720)
        .restorationBehavior(.disabled)
        .handlesExternalEvents(matching: [])
        .commandsRemoved()

        Window("About Runa", id: Self.aboutWindow) { AboutView() }
            .windowResizability(.contentSize)
            .restorationBehavior(.disabled)
            .handlesExternalEvents(matching: [])
            .commandsRemoved()

        Settings { SettingsView(worktrees: delegate.model.worktrees) }
    }
}

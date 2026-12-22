import AppKit
import RunaCore

/// Saves before the app quits and takes files that other apps open.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    /// What the user opened before the app was ready.
    private var waiting: [URL]? = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A write to a terminal whose process ended must not end the app.
        signal(SIGPIPE, SIG_IGN)
        updateMenusBeforeShortcuts()
        TerminalNotifier.shared.start()
        DisplaySetupMonitor.shared.start()
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowCameToFront), name: NSWindow.didBecomeMainNotification, object: nil)
        let stored = UserDefaults.standard.string(forKey: AppSettings.appearance) ?? ""
        (AppearanceSetting(rawValue: stored) ?? .auto).apply()
        Task {
            let urls = waiting ?? []
            waiting = nil
            await model.start(urls)
        }
    }

    /// SwiftUI updates a menu only when it opens (seen on macOS 27.3). A shortcut of an item that was disabled before
    /// would do nothing, for example ⌘F right after the launch.
    private func updateMenusBeforeShortcuts() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if !event.modifierFlags.isDisjoint(with: [.command, .control]) {
                MainActor.assumeIsolated {
                    for menu in NSApp.mainMenu?.items.compactMap(\.submenu) ?? [] {
                        menu.delegate?.menuNeedsUpdate?(menu)
                    }
                }
            }
            return event
        }
    }

    /// Delivered for each window of the app that becomes the main window.
    @objc private func windowCameToFront(_ notification: Notification) {
        if let window = notification.object as? NSWindow { model.cameToFront(window) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        TerminalNotifier.shared.clear()
        model.terminal.clearAttention()
        for file in model.files.values { file.terminal.clearAttention() }
        Task {
            await model.checkAllDisks()
            guard model.isLibraryStarted else { return }
            await model.library.refreshAll()
            model.findFinishedWorktrees()
            if NSApp.isActive { model.setAutoFetch(true) }
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        model.setAutoFetch(false)
        Task { await model.flushAll() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if waiting != nil {
            waiting? += urls
        } else {
            Task { for request in urls.compactMap(OpenRequest.init) { await model.open(request) } }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            model.prepareToQuit()
            await model.flushAll()
            let unsaved = model.openDocuments.flatMap(\.unsavedDocuments)
            let quits = unsaved.isEmpty || confirmQuit(unsaved)
            model.isQuitting = quits
            if quits {
                model.proposals.dismiss()
                for file in model.files.values { file.end() }
                await model.chat.end()
            }
            // The question can come after the last window closed. The text needs a window.
            if !quits, !model.document.unsavedDocuments.isEmpty { model.windows.main() }
            sender.reply(toApplicationShouldTerminate: quits)
        }
        return .terminateLater
    }

    private func confirmQuit(_ documents: [DocumentID]) -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Some text is not saved")
        alert.informativeText = String(
            localized: "These files wait for your decision: \(documents.map(\.path).joined(separator: ", "))")
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.addButton(withTitle: String(localized: "Quit and Lose the Text")).hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }
}

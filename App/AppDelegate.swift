import AppKit
import RunaCore

/// Saves before the app quits and takes files that other apps open.
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A write to a terminal whose process ended must not end the app.
        signal(SIGPIPE, SIG_IGN)
        let stored = UserDefaults.standard.string(forKey: AppSettings.appearance) ?? ""
        (AppearanceSetting(rawValue: stored) ?? .auto).apply()
        Task { await model.start() }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        Task {
            await model.document.checkDisk()
            await model.library.refreshAll()
            model.tidyWorktrees()
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        Task { await model.document.flush() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { for url in urls { await model.open(url) } }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await model.document.flush()
            let unsaved = model.document.unsavedDocuments
            let quits = unsaved.isEmpty || confirmQuit(unsaved)
            if quits {
                model.proposals.dismiss()
                await model.chat.end()
            }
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

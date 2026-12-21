import AppKit
import FeatureTerminal
import UserNotifications

/// Tells the user that Claude waits in a terminal tab while a different app is in front. macOS asks for the permission
/// the first time that there is something to tell.
final class TerminalNotifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = TerminalNotifier()
    /// What a click on the notification of a tab does, while the tab is still there.
    private struct Target {
        weak var terminal: TerminalModel?
        let session: TerminalSession.ID
        let show: () -> Void

        @MainActor var isOpen: Bool { terminal?.sessions.contains { $0.id == session } == true }
    }

    private var actions: [String: Target] = [:]

    private var center: UNUserNotificationCenter { .current() }

    /// Without it, macOS does not tell Runa about a click.
    func start() { center.delegate = self }

    /// `show`: brings the window of the terminal to the front.
    func watch(_ terminal: TerminalModel, show: @escaping () -> Void) {
        terminal.onAttention = { [weak self, weak terminal] session, appIsActive in
            guard session.isClaude, !appIsActive else { return }
            self?.notify(session, target: Target(terminal: terminal, session: session.id, show: show))
        }
    }

    private func notify(_ session: TerminalSession, target: Target) {
        let id = session.id.uuidString
        actions = actions.filter { $0.value.isOpen }
        actions[id] = target
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Claude waits for you")
        // Nothing from the terminal: only where it is.
        content.body = session.directory.lastPathComponent
        Task {
            guard (try? await center.requestAuthorization(options: [.alert])) == true, !NSApp.isActive else { return }
            // The same identifier replaces an older one of this tab.
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }

    /// Runa is in front again: the dots on the tabs say the rest.
    func clear() {
        guard !actions.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: Array(actions.keys))
        actions = actions.filter { $0.value.isOpen }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let id = response.notification.request.identifier
        await MainActor.run {
            NSApp.activate()
            guard let target = actions.removeValue(forKey: id), target.isOpen else { return }
            target.show()
            target.terminal?.reveal(target.session)
        }
    }
}

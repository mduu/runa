import Foundation

/// Watches a notification of any sender, on the main queue, until it is released. The handler gets the sender's
/// identity: the sender itself does not cross to the main actor.
final class NotificationWatch {
    private let token: NSObjectProtocol

    init(_ name: Notification.Name, _ handle: @escaping @MainActor @Sendable (ObjectIdentifier?) -> Void) {
        token = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { notification in
            let sender = (notification.object as AnyObject?).map(ObjectIdentifier.init)
            MainActor.assumeIsolated { handle(sender) }
        }
    }

    deinit { NotificationCenter.default.removeObserver(token) }
}

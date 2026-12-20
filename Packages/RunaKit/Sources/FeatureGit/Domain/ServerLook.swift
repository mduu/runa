import Foundation

/// When this Mac last asked the server for new commits.
public enum ServerLook: Equatable, Sendable {
    case never
    /// git empties `FETCH_HEAD` before it asks, so an empty file means that no answer came.
    case failed(Date)
    case worked(Date)

    static func newest(_ files: [(date: Date, size: Int)]) -> ServerLook {
        guard let file = files.max(by: { $0.date < $1.date }) else { return .never }
        return file.size > 0 ? .worked(file.date) : .failed(file.date)
    }
}

/// How often Runa asks the servers by itself.
public enum AutoFetch {
    public static let interval: TimeInterval = 15 * 60

    /// The seconds until the next time. Zero: now.
    public static func delay(last: Date?, now: Date) -> TimeInterval {
        guard let last else { return 0 }
        // A clock that went back must not stop it for a long time.
        return min(max(interval - now.timeIntervalSince(last), 0), interval)
    }
}

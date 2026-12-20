import Foundation

/// How much of the subscription's limits is used: the 5-hour window and the week (adapted from Sylvra).
public struct ClaudeUsage: Equatable, Sendable {
    public struct Window: Equatable, Sendable {
        /// Used share, 0…1.
        public var utilization: Double
        public var resetsAt: Date?
        public var isBlocked: Bool

        public init(utilization: Double, resetsAt: Date?, isBlocked: Bool = false) {
            self.utilization = utilization
            self.resetsAt = resetsAt
            self.isBlocked = isBlocked
        }

        /// The share that is left. A window after its reset is full again.
        public func remaining(at now: Date = .now) -> Double {
            if let resetsAt, now >= resetsAt { return 1 }
            return isBlocked ? 0 : min(max(1 - utilization, 0), 1)
        }
    }

    public var fiveHour: Window?
    public var week: Window?
    public var updatedAt: Date

    public init(fiveHour: Window? = nil, week: Window? = nil, updatedAt: Date = .now) {
        self.fiveHour = fiveHour
        self.week = week
        self.updatedAt = updatedAt
    }

    /// A report does not name each window. An old value stays until its reset.
    public func merging(_ newer: ClaudeUsage) -> ClaudeUsage {
        func keep(_ old: Window?) -> Window? {
            guard let old, let reset = old.resetsAt, reset > newer.updatedAt else { return nil }
            return old
        }
        return ClaudeUsage(
            fiveHour: newer.fiveHour ?? keep(fiveHour), week: newer.week ?? keep(week), updatedAt: newer.updatedAt)
    }

    init?(event: [String: Any], now: Date = .now) {
        guard let info = event["rate_limit_info"] as? [String: Any],
            let windows = info["unifiedWindows"] as? [String: [String: Any]]
        else { return nil }
        func window(_ name: String) -> Window? {
            guard let raw = windows[name], let used = raw["utilization"] as? Double else { return nil }
            let status = raw["status"] as? String ?? "allowed"
            return Window(
                utilization: used,
                resetsAt: (raw["resetsAt"] as? Double).map(Date.init(timeIntervalSince1970:)),
                isBlocked: status != "allowed" && status != "allowed_warning")
        }
        self.init(fiveHour: window("five_hour"), week: window("seven_day"), updatedAt: now)
        if fiveHour == nil, week == nil { return nil }
    }
}

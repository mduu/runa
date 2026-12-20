import Foundation

/// How much of the subscription's limits is used: the 5-hour window, the week, and the week of Fable (adapted from
/// Sylvra).
public struct ClaudeUsage: Codable, Equatable, Sendable {
    public struct Window: Codable, Equatable, Sendable {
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

    public enum Level: Equatable, Sendable {
        case plenty
        /// 20 % or less left.
        case low
        /// Less than 10 % left.
        case critical

        init(remaining: Double) { self = remaining < 0.1 ? .critical : remaining <= 0.2 ? .low : .plenty }
    }

    public var fiveHour: Window?
    public var week: Window?
    /// Reported only after the use of Fable.
    public var fable: Window?
    public var updatedAt: Date

    public init(fiveHour: Window? = nil, week: Window? = nil, fable: Window? = nil, updatedAt: Date = .now) {
        self.fiveHour = fiveHour
        self.week = week
        self.fable = fable
        self.updatedAt = updatedAt
    }

    /// A report does not name each window. An old value stays until its reset.
    public func merging(_ newer: ClaudeUsage) -> ClaudeUsage {
        func keep(_ old: Window?) -> Window? {
            guard let old, let reset = old.resetsAt, reset > newer.updatedAt else { return nil }
            return old
        }
        return ClaudeUsage(
            fiveHour: newer.fiveHour ?? keep(fiveHour), week: newer.week ?? keep(week),
            fable: newer.fable ?? keep(fable), updatedAt: newer.updatedAt)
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
        self.init(
            fiveHour: window("five_hour"), week: window("seven_day"),
            fable: window("seven_day_overage_included"), updatedAt: now)
        if fiveHour == nil, week == nil, fable == nil { return nil }
    }
}

import RunaCore

/// How far the changes of a working copy have come: saved, committed, pushed (pure).
public struct ChangeState: Equatable, Sendable {
    public enum Headline: Equatable, Sendable {
        case operation(RepositoryStatus.Operation)
        case notCommitted(Int)
        /// The branch has no counterpart on the server.
        case notPublished
        case notPushed(Int)
        case newOnServer(Int)
        case upToDate
    }

    /// Changed files that are not committed.
    public let files: Int
    /// `nil`: the branch is not on the server.
    public let unpushed: Int?
    public let newOnServer: Int
    public let operation: RepositoryStatus.Operation?

    public init(_ status: RepositoryStatus) {
        files = status.changes.count
        unpushed = status.upstream == nil ? nil : status.ahead
        newOnServer = status.behind
        operation = status.operation
    }

    public var isCommitted: Bool { files == 0 }
    public var isPushed: Bool { unpushed == 0 }

    /// The first thing that is still open.
    public var headline: Headline {
        if let operation { return .operation(operation) }
        if files > 0 { return .notCommitted(files) }
        guard let unpushed else { return .notPublished }
        if unpushed > 0 { return .notPushed(unpushed) }
        return newOnServer > 0 ? .newOnServer(newOnServer) : .upToDate
    }
}
